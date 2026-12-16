import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_errors.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/gps_position.dart';
import '../../domain/models/sentence_log_entry.dart';
import '../../domain/protocols/nmea/nmea_builder.dart';
import '../../domain/protocols/taip/taip_builder.dart';
import '../../domain/transmission/abstract_transmitter.dart';
import '../../domain/transmission/transmitter_factory.dart';
import 'location_provider.dart';

// ── Protocol builders ─────────────────────────────────────────────────────────

final nmeaBuilderProvider = Provider<NmeaBuilder>((ref) => const NmeaBuilder());
final taipBuilderProvider = Provider<TaipBuilder>((ref) => const TaipBuilder());

/// Injectable factory provider. Override in tests with a mock factory.
final transmitterFactoryProvider = Provider<TransmitterFactory>(
  (ref) => createTransmitter,
);

// ── Transmission state ────────────────────────────────────────────────────────

class TransmissionState {
  /// Whether the user wants transmission to run. This is user intent, not a
  /// report about the transport, so a failed start still shows OFF once the
  /// failure has been handled.
  final bool isActive;

  final TransmitterStatus transmitterStatus;

  /// Whether [clientCount] describes real peers (TCP/WebSocket) or is not
  /// knowable (datagram transports).
  final bool tracksRecipients;

  final int clientCount;

  /// Logical sentences the transport accepted for delivery, locally.
  final int totalTxCount;

  /// Logical sentences that were produced but not accepted (no recipients,
  /// not ready or write failure).
  final int undeliveredCount;

  final String? error;
  final DateTime? lastTxTime;

  const TransmissionState({
    this.isActive = false,
    this.transmitterStatus = TransmitterStatus.idle,
    this.tracksRecipients = false,
    this.clientCount = 0,
    this.totalTxCount = 0,
    this.undeliveredCount = 0,
    this.error,
    this.lastTxTime,
  });

  bool get isConnected => transmitterStatus == TransmitterStatus.connected;

  bool get isReconnecting =>
      transmitterStatus == TransmitterStatus.reconnecting;

  TransmissionState copyWith({
    bool? isActive,
    TransmitterStatus? transmitterStatus,
    bool? tracksRecipients,
    int? clientCount,
    int? totalTxCount,
    int? undeliveredCount,
    String? error,
    bool clearError = false,
    DateTime? lastTxTime,
  }) {
    return TransmissionState(
      isActive: isActive ?? this.isActive,
      transmitterStatus: transmitterStatus ?? this.transmitterStatus,
      tracksRecipients: tracksRecipients ?? this.tracksRecipients,
      clientCount: clientCount ?? this.clientCount,
      totalTxCount: totalTxCount ?? this.totalTxCount,
      undeliveredCount: undeliveredCount ?? this.undeliveredCount,
      error: clearError ? null : (error ?? this.error),
      lastTxTime: lastTxTime ?? this.lastTxTime,
    );
  }
}

// ── Sentence log ──────────────────────────────────────────────────────────────

const int _maxLogEntries = 50;

/// Rolling log of the last [_maxLogEntries] transmitted sentences.
class SentenceLogNotifier extends Notifier<List<SentenceLogEntry>> {
  @override
  List<SentenceLogEntry> build() => [];

  /// Appends one or more frames with a single state update.
  void addAll(Iterable<String> sentences, {DateTime? at}) {
    final timestamp = at ?? DateTime.now();
    final queue = Queue<SentenceLogEntry>.from(state);
    for (final sentence in sentences) {
      final trimmed = sentence.trim();
      if (trimmed.isEmpty) continue;
      queue.addLast(SentenceLogEntry(sentence: trimmed, timestamp: timestamp));
    }
    while (queue.length > _maxLogEntries) {
      queue.removeFirst();
    }
    state = queue.toList();
  }

  void add(String sentence) => addAll([sentence]);

  void clear() => state = [];
}

final sentenceLogProvider =
    NotifierProvider<SentenceLogNotifier, List<SentenceLogEntry>>(
      SentenceLogNotifier.new,
    );

// ── Transmission coordinator ──────────────────────────────────────────────────

/// Owns the transmitter lifecycle.
///
/// Invariants:
/// * `_desiredRunning` is the user's intent; it is the only thing a restart
///   may consult. `stop()` clears it before anything else, so an in-flight
///   restart can never bring transmission back.
/// * Every session gets a generation number. Async continuations check it and
///   bail out when a newer session exists, which keeps late socket connects,
///   delayed starts, slow stops, and stale stream events from touching current
///   state.
/// * Sends are serialised and bounded to the newest observation: at most one
///   write is in flight and at most one position waits behind it.
class TransmissionCoordinator extends Notifier<TransmissionState> {
  BaseTransmitter? _transmitter;
  StreamSubscription<int>? _clientCountSubscription;
  StreamSubscription<TransmitterStatus>? _statusSubscription;
  Timer? _restartDebounce;

  bool _desiredRunning = false;
  int _generation = 0;
  bool _sending = false;
  GpsPosition? _pendingPosition;

  @override
  TransmissionState build() {
    ref.listen(positionStreamProvider, (_, next) {
      next.whenData((position) {
        if (!_desiredRunning) return;
        _pendingPosition = position;
        unawaited(_drain());
      });
    });

    ref.listen(appSettingsProvider, (previous, next) {
      if (previous == null) return;
      if (_transportConfigChanged(previous, next) && _desiredRunning) {
        _scheduleRestart();
      }
    });

    ref.onDispose(() {
      _restartDebounce?.cancel();
      _restartDebounce = null;
      _desiredRunning = false;
      _generation++;
      unawaited(_teardown());
    });

    return const TransmissionState();
  }

  // ── Public API ───────────────────────────────────────────────────────────

  Future<void> start() async {
    if (_desiredRunning) return;
    _desiredRunning = true;
    ref.read(transmissionActiveIntentProvider.notifier).setActive(true);
    await _startSession();
  }

  Future<void> stop() async {
    // Intent first: nothing scheduled may resurrect the session.
    _desiredRunning = false;
    _restartDebounce?.cancel();
    _restartDebounce = null;
    _pendingPosition = null;
    final stopGeneration = ++_generation;

    ref.read(transmissionActiveIntentProvider.notifier).setActive(false);

    await _teardown();
    // Guard against a subsequent `start()` that ran while `_teardown()` was
    // awaiting `transmitter.stop()`: never wipe the new active session's state.
    if (ref.mounted && stopGeneration == _generation) {
      state = const TransmissionState();
    }
  }

  /// Called from [AppLifecycleState.resumed]. Restarts only when the
  /// transmitter is genuinely dead; an active connect or reconnect keeps its
  /// in-flight handshake/backoff.
  Future<void> verifyHealth() async {
    if (!_desiredRunning) return;
    final tx = _transmitter;
    if (tx == null) {
      await _startSession();
      return;
    }
    if (!tx.isRunning &&
        tx.status != TransmitterStatus.reconnecting &&
        tx.status != TransmitterStatus.connecting) {
      await _restart();
    }
  }

  // ── Lifecycle internals ──────────────────────────────────────────────────

  Future<void> _startSession() async {
    final generation = ++_generation;
    final settings = ref.read(appSettingsProvider);

    BaseTransmitter transmitter;
    try {
      transmitter = ref.read(transmitterFactoryProvider)(
        settings.connectionMethodIndex,
      );
    } catch (e) {
      await _failStart(describeTransmissionError(e), generation);
      return;
    }

    _transmitter = transmitter;

    // Subscribe before start: the transports emit their initial status and
    // client count during start(), and broadcast streams do not replay.
    _clientCountSubscription = transmitter.clientCountStream.listen((count) {
      if (generation != _generation) return;
      state = state.copyWith(clientCount: count);
    });
    _statusSubscription = transmitter.statusStream.listen((status) {
      if (generation != _generation) return;
      state = state.copyWith(transmitterStatus: status);
    });

    state = state.copyWith(
      isActive: true,
      transmitterStatus: TransmitterStatus.connecting,
      tracksRecipients: transmitter.tracksRecipients,
      clientCount: 0,
      clearError: true,
    );

    try {
      await transmitter.start(settings);
    } catch (e) {
      if (generation != _generation) {
        await _discard(transmitter);
        return;
      }
      await _failStart(describeTransmissionError(e), generation);
      return;
    }

    if (!ref.mounted || generation != _generation || !_desiredRunning) {
      // A stop (or a newer session) landed while start() was still running.
      // The transport may have finished binding after cleanup, so close it
      // here as well: the user's OFF must win over a late start.
      await _discard(transmitter);
      return;
    }

    // Report what the transport actually says instead of assuming success: a
    // TCP client/WebSocket may have failed and scheduled a reconnect.
    state = state.copyWith(
      transmitterStatus: transmitter.status,
      clientCount: transmitter.connectedClientCount,
    );
  }

  Future<void> _failStart(String message, int generation) async {
    if (!ref.mounted || generation != _generation) return;
    _desiredRunning = false;
    ref.read(transmissionActiveIntentProvider.notifier).setActive(false);
    state = state.copyWith(
      isActive: false,
      transmitterStatus: TransmitterStatus.error,
      tracksRecipients: false,
      clientCount: 0,
      error: message,
    );
    await _teardown();
  }

  /// Stops and disposes a transmitter that is no longer the current session.
  Future<void> _discard(BaseTransmitter transmitter) async {
    try {
      await transmitter.stop();
    } catch (e) {
      debugPrint('[TransmissionCoordinator] late stop failed: $e');
    }
    transmitter.dispose();
  }

  Future<void> _restart() async {
    if (!_desiredRunning) return;
    // Bump generation BEFORE teardown so an in-flight `_startSession()` whose
    // `start()` fails when `_teardown()` closes it does not invoke
    // `_failStart()` and abort the restart.
    final restartGeneration = ++_generation;
    await _teardown();
    if (!_desiredRunning || restartGeneration != _generation) return;
    await _startSession();
  }

  void _scheduleRestart() {
    _restartDebounce?.cancel();
    _restartDebounce = Timer(const Duration(milliseconds: 300), () {
      _restartDebounce = null;
      unawaited(_restart());
    });
  }

  Future<void> _teardown() async {
    final clientSubscription = _clientCountSubscription;
    final statusSubscription = _statusSubscription;
    _clientCountSubscription = null;
    _statusSubscription = null;
    await clientSubscription?.cancel();
    await statusSubscription?.cancel();

    final transmitter = _transmitter;
    _transmitter = null;
    if (transmitter == null) return;

    try {
      await transmitter.stop();
    } catch (e) {
      // Cleanup must never fail the caller; the session is being discarded.
      debugPrint('[TransmissionCoordinator] stop failed: $e');
    }
    transmitter.dispose();
  }

  // ── Sending ─────────────────────────────────────────────────────────────

  /// Drains the single-slot queue, one write at a time.
  Future<void> _drain() async {
    if (_sending) return;
    _sending = true;
    final generation = _generation;
    try {
      while (_pendingPosition != null &&
          _desiredRunning &&
          generation == _generation) {
        final position = _pendingPosition!;
        _pendingPosition = null;
        await _dispatch(position, generation);
      }
    } finally {
      _sending = false;
      // If a newer generation queued a position while this generation's write
      // was finishing, start draining it immediately instead of stranding it.
      if (_pendingPosition != null && _desiredRunning) {
        unawaited(_drain());
      }
    }
  }

  Future<void> _dispatch(GpsPosition position, int generation) async {
    final transmitter = _transmitter;
    if (transmitter == null) return;

    final settings = ref.read(appSettingsProvider);
    final List<String> messages;
    try {
      messages = settings.protocol == ProtocolType.taip
          ? ref
                .read(taipBuilderProvider)
                .buildAllEnabled(position, settings, now: DateTime.now())
          : ref.read(nmeaBuilderProvider).buildAllEnabled(position, settings);
    } catch (e) {
      state = state.copyWith(error: 'Could not encode position: $e');
      return;
    }

    if (messages.isEmpty) return;

    final outcome = await transmitter.sendMultiple(messages);
    if (!ref.mounted || generation != _generation || !_desiredRunning) return;

    final logicalFrames = _splitLogicalFrames(messages, settings.protocol);
    final frameCount = logicalFrames.length;

    switch (outcome) {
      case SendOutcome.accepted:
        ref.read(sentenceLogProvider.notifier).addAll(logicalFrames);
        state = state.copyWith(
          totalTxCount: state.totalTxCount + frameCount,
          lastTxTime: DateTime.now(),
          clearError: true,
        );
      case SendOutcome.noRecipients:
      case SendOutcome.notReady:
        state = state.copyWith(
          undeliveredCount: state.undeliveredCount + frameCount,
        );
      case SendOutcome.failed:
        state = state.copyWith(
          undeliveredCount: state.undeliveredCount + frameCount,
          error:
              'Could not send $frameCount frame(s); '
              'check the connection.',
        );
    }
  }

  /// Splits bundled transmissions into individual logical sentences for
  /// accurate logging and counting without altering what went on the wire.
  static List<String> _splitLogicalFrames(
    List<String> payloads,
    ProtocolType protocol,
  ) {
    final frames = <String>[];
    for (final payload in payloads) {
      if (protocol == ProtocolType.taip) {
        for (final match in RegExp(r'>[^<]+<').allMatches(payload)) {
          frames.add(match.group(0)!);
        }
      } else {
        for (final line in payload.split('\r\n')) {
          final trimmed = line.trim();
          if (trimmed.isNotEmpty) frames.add(trimmed);
        }
      }
    }
    return frames.isEmpty ? payloads : frames;
  }

  /// Only connection-affecting changes require a transport restart. Toggling a
  /// sentence, display format, update frequency, or network label must not
  /// drop active connections.
  static bool _transportConfigChanged(AppSettings previous, AppSettings next) {
    return previous.connectionMethodIndex != next.connectionMethodIndex ||
        previous.socketPort != next.socketPort ||
        previous.targetIpAddress != next.targetIpAddress ||
        previous.targetPort != next.targetPort ||
        previous.multicastGroupAddress != next.multicastGroupAddress ||
        previous.websocketPort != next.websocketPort ||
        previous.websocketUrl != next.websocketUrl;
  }
}

final transmissionCoordinatorProvider =
    NotifierProvider<TransmissionCoordinator, TransmissionState>(
      TransmissionCoordinator.new,
    );

/// Maps start failures onto text a user can act on.
String describeTransmissionError(Object error) {
  if (error is AppError) return error.message;
  return 'Could not start transmission: $error';
}
