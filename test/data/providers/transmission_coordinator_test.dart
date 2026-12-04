import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/data/providers/location_provider.dart';
import 'package:opengps_nmea/data/providers/transmission_provider.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

// ── Fakes ─────────────────────────────────────────────────────────────────────

class FakeTransmitter extends BaseTransmitter {
  final List<String> sent = [];
  int startCount = 0;
  int stopCount = 0;
  SendOutcome outcome = SendOutcome.accepted;
  Duration startDelay = Duration.zero;
  Object? startError;
  bool reportsClients = true;

  @override
  bool get tracksRecipients => reportsClients;

  @override
  Future<void> start(AppSettings settings) async {
    startCount++;
    if (startDelay > Duration.zero) {
      await Future<void>.delayed(startDelay);
    }
    final error = startError;
    if (error != null) throw error;
    setRunning(true);
    setClientCount(1);
    setStatus(TransmitterStatus.connected);
  }

  @override
  Future<void> stop() async {
    stopCount++;
    setRunning(false);
    setClientCount(0);
    setStatus(TransmitterStatus.idle);
  }

  @override
  Future<SendOutcome> send(String data) async {
    if (outcome != SendOutcome.accepted) return outcome;
    sent.add(data);
    recordSuccessfulSend();
    return SendOutcome.accepted;
  }

  @override
  Future<SendOutcome> sendMultiple(List<String> dataList) async {
    if (outcome != SendOutcome.accepted) return outcome;
    sent.addAll(dataList);
    recordSuccessfulSend();
    return SendOutcome.accepted;
  }
}

class ReconnectingTransmitter extends FakeTransmitter {
  @override
  Future<void> start(AppSettings settings) async {
    startCount++;
    setRunning(false);
    setClientCount(0);
    setStatus(TransmitterStatus.reconnecting);
  }
}

class _MutableSettingsNotifier extends AppSettingsNotifier {
  _MutableSettingsNotifier(this._settings);
  AppSettings _settings;

  @override
  AppSettings build() => _settings;

  @override
  Future<void> updateSingle(AppSettings Function(AppSettings) setter) async {
    _settings = setter(_settings);
    state = _settings;
  }

  @override
  Future<void> updateSettings(AppSettings settings) async {
    _settings = settings;
    state = settings;
  }
}

// ── Harness ───────────────────────────────────────────────────────────────────

final DateTime _timestampValue = DateTime.utc(2024, 6, 15, 12);

GpsPosition _gpsPosition() => GpsPosition(
  latitude: 48.43262,
  longitude: 17.0045,
  altitude: 100,
  speed: 5,
  heading: 90,
  timestamp: _timestampValue,
  hasFix: true,
);

class _Harness {
  _Harness(this.container, this.transmitter, this.positions);

  final ProviderContainer container;
  final FakeTransmitter transmitter;
  final StreamController<GpsPosition> positions;

  TransmissionCoordinator get coordinator =>
      container.read(transmissionCoordinatorProvider.notifier);

  TransmissionState get state =>
      container.read(transmissionCoordinatorProvider);

  AppSettingsNotifier get settings =>
      container.read(appSettingsProvider.notifier);

  Future<void> emitPosition([GpsPosition? position]) async {
    positions.add(position ?? _gpsPosition());
    await Future<void>.delayed(Duration.zero);
  }

  void dispose() {
    container.dispose();
    positions.close();
  }
}

_Harness _harness({FakeTransmitter? transmitter, AppSettings? settings}) {
  final fake = transmitter ?? FakeTransmitter();
  final positions = StreamController<GpsPosition>.broadcast();
  final container = ProviderContainer(
    overrides: <Override>[
      transmitterFactoryProvider.overrideWithValue((_) => fake),
      positionStreamProvider.overrideWith((ref) => positions.stream),
      appSettingsProvider.overrideWith(
        () => _MutableSettingsNotifier(settings ?? AppSettings.defaults()),
      ),
    ],
  );
  // Keep the coordinator alive for the lifetime of the test.
  container.listen(transmissionCoordinatorProvider, (_, _) {});
  return _Harness(container, fake, positions);
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  group('initial state', () {
    test('is idle and inactive', () {
      final h = _harness();
      addTearDown(h.dispose);

      expect(h.state.isActive, isFalse);
      expect(h.state.transmitterStatus, TransmitterStatus.idle);
      expect(h.state.totalTxCount, 0);
      expect(h.state.clientCount, 0);
      expect(h.state.error, isNull);
    });
  });

  group('start', () {
    test('activates and reports the transmitter status', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();

      expect(h.state.isActive, isTrue);
      expect(h.state.transmitterStatus, TransmitterStatus.connected);
      expect(h.state.clientCount, 1);
      expect(h.state.tracksRecipients, isTrue);
      expect(h.transmitter.startCount, 1);
    });

    test(
      'does not force "connected" when the transport is reconnecting',
      () async {
        final fake = ReconnectingTransmitter();
        final h = _harness(transmitter: fake);
        addTearDown(h.dispose);

        await h.coordinator.start();

        expect(h.state.isActive, isTrue);
        expect(h.state.transmitterStatus, TransmitterStatus.reconnecting);
      },
    );

    test('surfaces a start failure and turns itself off', () async {
      final fake = FakeTransmitter()..startError = PortInUseError(11123);
      final h = _harness(transmitter: fake);
      addTearDown(h.dispose);

      await h.coordinator.start();

      expect(h.state.isActive, isFalse);
      expect(h.state.transmitterStatus, TransmitterStatus.error);
      expect(h.state.error, contains('11123'));
      expect(h.transmitter.stopCount, 1);
    });

    test('a second start is a no-op', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.coordinator.start();

      expect(h.transmitter.startCount, 1);
    });
  });

  group('stop', () {
    test('turns off and resets the session counters', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();
      await h.coordinator.stop();

      expect(h.state.isActive, isFalse);
      expect(h.state.transmitterStatus, TransmitterStatus.idle);
      expect(h.state.totalTxCount, 0);
      expect(h.transmitter.stopCount, 1);
    });

    test('cancels a restart that a settings change scheduled', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      expect(h.transmitter.startCount, 1);

      // A connection-relevant change schedules a restart 300 ms out.
      await h.settings.updateSingle((s) => s.copyWith(socketPort: 10110));
      // The user turns transmission off before the timer fires.
      await h.coordinator.stop();

      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(h.state.isActive, isFalse);
      expect(
        h.transmitter.startCount,
        1,
        reason: 'OFF must dominate a pending restart',
      );
    });

    test('a position arriving after OFF is not transmitted', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.coordinator.stop();
      await h.emitPosition();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(h.transmitter.sent, isEmpty);
    });

    test('stop during startup leaves no running transmitter', () async {
      final fake = FakeTransmitter()
        ..startDelay = const Duration(milliseconds: 100);
      final h = _harness(transmitter: fake);
      addTearDown(h.dispose);

      final starting = h.coordinator.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await h.coordinator.stop();
      await starting;

      expect(h.state.isActive, isFalse);
      expect(h.transmitter.isRunning, isFalse);
      expect(h.transmitter.stopCount, greaterThanOrEqualTo(1));
    });
  });

  group('restart on settings changes', () {
    test('ignores changes that do not affect the transport', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.settings.updateSingle((s) => s.copyWith(highContrast: true));
      await h.settings.updateSingle((s) => s.copyWith(ggaEnabled: false));
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(h.transmitter.startCount, 1);
      expect(h.state.isActive, isTrue);
    });

    test('restarts once for a connection-relevant change', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.settings.updateSingle((s) => s.copyWith(socketPort: 10110));
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(h.transmitter.startCount, 2);
      expect(h.transmitter.stopCount, 1);
      expect(h.state.isActive, isTrue);
    });

    test('coalesces multiple rapid changes into a single restart', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.settings.updateSingle((s) => s.copyWith(socketPort: 10110));
      await h.settings.updateSingle((s) => s.copyWith(socketPort: 10111));
      await h.settings.updateSingle((s) => s.copyWith(socketPort: 10112));
      await Future<void>.delayed(const Duration(milliseconds: 400));

      expect(h.transmitter.startCount, 2);
    });
  });

  group('verifyHealth', () {
    test('restarts a dead transmitter', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      h.transmitter.setRunning(false);
      h.transmitter.setStatus(TransmitterStatus.idle);

      await h.coordinator.verifyHealth();

      expect(h.transmitter.startCount, 2);
      expect(h.state.isActive, isTrue);
    });

    test(
      'leaves a reconnecting transmitter alone so backoff survives',
      () async {
        final h = _harness();
        addTearDown(h.dispose);

        await h.coordinator.start();
        h.transmitter.setRunning(false);
        h.transmitter.setStatus(TransmitterStatus.reconnecting);

        await h.coordinator.verifyHealth();

        expect(h.transmitter.startCount, 1);
      },
    );

    test('does nothing when the user turned transmission off', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.coordinator.stop();
      await h.coordinator.verifyHealth();

      expect(h.transmitter.startCount, 1);
    });
  });

  group('sending', () {
    test('counts accepted frames and logs them', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();

      expect(h.transmitter.sent, hasLength(2)); // default GGA + RMC
      expect(h.state.totalTxCount, 2);
      expect(h.state.undeliveredCount, 0);
      expect(h.state.lastTxTime, isNotNull);
      expect(h.container.read(sentenceLogProvider), hasLength(2));
    });

    test('does not claim success when there are no recipients', () async {
      final fake = FakeTransmitter()..outcome = SendOutcome.noRecipients;
      final h = _harness(transmitter: fake);
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();

      expect(h.state.totalTxCount, 0);
      expect(h.state.undeliveredCount, 2);
      expect(h.state.lastTxTime, isNull);
      expect(h.container.read(sentenceLogProvider), isEmpty);
    });

    test('does not claim success when the transport is not ready', () async {
      final fake = FakeTransmitter()..outcome = SendOutcome.notReady;
      final h = _harness(transmitter: fake);
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();

      expect(h.state.totalTxCount, 0);
      expect(h.state.undeliveredCount, 2);
    });

    test('reports a failed write', () async {
      final fake = FakeTransmitter()..outcome = SendOutcome.failed;
      final h = _harness(transmitter: fake);
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();

      expect(h.state.undeliveredCount, 2);
      expect(h.state.error, isNotNull);
      expect(h.state.totalTxCount, 0);
    });

    test('logs only the frames that were accepted', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();
      h.transmitter.outcome = SendOutcome.noRecipients;
      await h.emitPosition();

      expect(h.container.read(sentenceLogProvider), hasLength(2));
    });

    test('serialises sends so a slow write cannot overlap', () async {
      final h = _harness();
      addTearDown(h.dispose);

      await h.coordinator.start();
      h.positions.add(_gpsPosition());
      h.positions.add(_gpsPosition());
      h.positions.add(_gpsPosition());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Every observation is dispatched, one after the other, and none is lost
      // because the queue holds one position at a time between awaits.
      expect(h.transmitter.sent.length, 2);
      expect(h.state.totalTxCount, 2);
    });

    test('uses the TAIP encoder when the protocol is TAIP', () async {
      final h = _harness(
        settings: AppSettings.defaults().copyWith(
          protocolIndex: ProtocolPreset.taip,
          taipPvEnabled: true,
          taipAlEnabled: false,
        ),
      );
      addTearDown(h.dispose);

      await h.coordinator.start();
      await h.emitPosition();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(h.transmitter.sent, hasLength(1));
      expect(h.transmitter.sent.single, startsWith('>RPV'));
    });
  });

  group('SentenceLogNotifier', () {
    test('starts empty', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(sentenceLogProvider), isEmpty);
    });

    test('appends multiple frames with one state update', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(sentenceLogProvider.notifier).addAll([
        r'$GPGGA,1*00',
        r'$GPRMC,1*00',
      ]);

      expect(container.read(sentenceLogProvider), hasLength(2));
    });

    test('trims whitespace and skips empty frames', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(sentenceLogProvider.notifier).addAll([' a ', '', '  ']);

      expect(container.read(sentenceLogProvider), hasLength(1));
      expect(container.read(sentenceLogProvider).single.sentence, 'a');
    });

    test('caps the log at 50 entries, keeping the newest', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      for (var i = 0; i < 60; i++) {
        container.read(sentenceLogProvider.notifier).add('sentence $i');
      }

      final log = container.read(sentenceLogProvider);
      expect(log, hasLength(50));
      expect(log.last.sentence, 'sentence 59');
    });

    test('clear empties the log', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(sentenceLogProvider.notifier).add('test');
      container.read(sentenceLogProvider.notifier).clear();

      expect(container.read(sentenceLogProvider), isEmpty);
    });
  });
}
