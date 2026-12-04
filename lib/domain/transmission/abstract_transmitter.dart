import 'dart:async';

import 'package:opengps_nmea/domain/models/app_settings.dart';

/// Transmission lifecycle state.
enum TransmitterStatus {
  idle,
  connecting,
  connected,
  reconnecting,
  error,
}

/// What happened to a frame that was handed to a transport.
///
/// [accepted] means the transport wrote the frame locally (a socket write, a
/// datagram, a WebSocket queue entry). It never claims that a receiver parsed
/// it: TCP/UDP/WebSocket have no application-level acknowledgement.
enum SendOutcome {
  /// Handed to at least one destination.
  accepted,

  /// The transport is ready but has no destination (for example a TCP server
  /// with zero connected clients).
  noRecipients,

  /// The transport is not running or not connected.
  notReady,

  /// The transport tried and failed to write.
  failed,
}

abstract class BaseTransmitter {
  final _clientCountController = StreamController<int>.broadcast();
  final _connectionStateController = StreamController<bool>.broadcast();
  final _statusController = StreamController<TransmitterStatus>.broadcast();

  bool _isRunning = false;
  int _connectedClientCount = 0;
  TransmitterStatus _status = TransmitterStatus.idle;
  DateTime? _lastSuccessfulSend;

  Stream<int> get clientCountStream => _clientCountController.stream;
  Stream<bool> get connectionStateStream => _connectionStateController.stream;
  Stream<TransmitterStatus> get statusStream => _statusController.stream;

  bool get isRunning => _isRunning;
  int get connectedClientCount => _connectedClientCount;
  TransmitterStatus get status => _status;
  DateTime? get lastSuccessfulSend => _lastSuccessfulSend;

  /// Whether [connectedClientCount] describes real peers.
  ///
  /// Datagram transports have no way to know how many receivers exist, so they
  /// report no client count at all instead of a fabricated `1`.
  bool get tracksRecipients => false;

  Future<void> start(AppSettings settings);
  Future<void> stop();
  Future<SendOutcome> send(String data);

  /// Sends multiple messages.
  ///
  /// Subclasses may override to batch more efficiently (for example TCP writes
  /// every frame before flushing once). The default implementation reports the
  /// worst outcome of the individual sends.
  Future<SendOutcome> sendMultiple(List<String> dataList) async {
    if (dataList.isEmpty) return SendOutcome.notReady;

    var accepted = 0;
    var failed = false;
    SendOutcome other = SendOutcome.accepted;

    for (final data in dataList) {
      final outcome = await send(data);
      switch (outcome) {
        case SendOutcome.accepted:
          accepted++;
        case SendOutcome.failed:
          failed = true;
        case SendOutcome.noRecipients:
          other = SendOutcome.noRecipients;
        case SendOutcome.notReady:
          other = SendOutcome.notReady;
      }
    }

    if (accepted == dataList.length) return SendOutcome.accepted;
    if (accepted > 0) return SendOutcome.failed;
    return failed ? SendOutcome.failed : other;
  }

  void dispose() {
    _clientCountController.close();
    _connectionStateController.close();
    _statusController.close();
  }

  // ── Protected helpers ───────────────────────────────────────────────────

  void setRunning(bool value) {
    _isRunning = value;
    if (!_connectionStateController.isClosed) {
      _connectionStateController.add(value);
    }
  }

  void setStatus(TransmitterStatus s) {
    _status = s;
    if (!_statusController.isClosed) {
      _statusController.add(s);
    }
  }

  void setClientCount(int count) {
    _connectedClientCount = count;
    if (!_clientCountController.isClosed) {
      _clientCountController.add(count);
    }
  }

  void incrementClientCount() => setClientCount(_connectedClientCount + 1);

  void decrementClientCount() {
    if (_connectedClientCount > 0) {
      setClientCount(_connectedClientCount - 1);
    }
  }

  void recordSuccessfulSend() {
    _lastSuccessfulSend = DateTime.now();
  }
}
