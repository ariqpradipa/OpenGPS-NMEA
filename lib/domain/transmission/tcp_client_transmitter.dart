import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

/// Pushes frames to a single remote TCP endpoint, reconnecting with backoff.
class TcpClientTransmitter extends BaseTransmitter {
  TcpClientTransmitter({
    this.connectTimeout = const Duration(seconds: 5),
    this.writeTimeout = const Duration(
      seconds: DefaultSettings.tcpWriteTimeoutSeconds,
    ),
  });

  final Duration connectTimeout;
  final Duration writeTimeout;

  Socket? _socket;
  StreamSubscription<Uint8List>? _subscription;
  Timer? _reconnectTimer;
  AppSettings? _currentSettings;
  bool _intentionalStop = false;
  int _reconnectAttempts = 0;

  /// Incremented for every connect/stop so a late `Socket.connect` completion
  /// cannot resurrect a session the user already stopped.
  int _generation = 0;

  static const Duration _initialReconnectDelay = Duration(seconds: 3);
  static const Duration _maxReconnectDelay = Duration(seconds: 30);

  @override
  bool get tracksRecipients => true;

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;

    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _currentSettings = settings;
    _intentionalStop = false;
    _reconnectAttempts = 0;
    final generation = ++_generation;
    await _connect(settings, generation);
  }

  Future<void> _connect(AppSettings settings, int generation) async {
    if (_intentionalStop || generation != _generation) return;
    setStatus(TransmitterStatus.connecting);

    Socket socket;
    try {
      socket = await Socket.connect(
        settings.targetIpAddress,
        settings.targetPort,
        timeout: connectTimeout,
      );
    } catch (e) {
      if (generation != _generation || _intentionalStop) return;
      debugPrint('[TcpClientTransmitter] connect failed: $e');
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.reconnecting);
      _scheduleReconnect(generation);
      return;
    }

    // stop() (or a newer attempt) may have happened during the await.
    if (_intentionalStop || generation != _generation) {
      try {
        socket.destroy();
      } catch (_) {}
      return;
    }

    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {
      // Ignore if unsupported on the host platform.
    }

    _socket = socket;
    _reconnectAttempts = 0;
    setRunning(true);
    setClientCount(1);
    setStatus(TransmitterStatus.connected);

    _subscription = socket.listen(
      (_) {},
      onError: (Object _) => _handleDisconnect(socket),
      onDone: () => _handleDisconnect(socket),
      cancelOnError: true,
    );
  }

  void _handleDisconnect(Socket socket) {
    if (_intentionalStop) return;
    // Ignore callbacks from a socket that has already been replaced.
    if (!identical(socket, _socket)) return;

    _socket = null;
    final sub = _subscription;
    _subscription = null;
    unawaited(sub?.cancel());
    try {
      socket.destroy();
    } catch (e) {
      debugPrint('[TcpClientTransmitter] error destroying socket: $e');
    }

    setRunning(false);
    setClientCount(0);
    setStatus(TransmitterStatus.reconnecting);
    _scheduleReconnect(_generation);
  }

  void _scheduleReconnect(int generation) {
    if (_intentionalStop || _currentSettings == null) return;

    _reconnectTimer?.cancel();
    final delayMs =
        _initialReconnectDelay.inMilliseconds *
        (1 << _reconnectAttempts.clamp(0, 4));
    final rawDelay = Duration(milliseconds: delayMs);
    final delay = rawDelay > _maxReconnectDelay ? _maxReconnectDelay : rawDelay;

    _reconnectTimer = Timer(delay, () {
      if (_intentionalStop ||
          generation != _generation ||
          _currentSettings == null) {
        return;
      }
      _reconnectAttempts++;
      unawaited(_connect(_currentSettings!, generation));
    });
  }

  @override
  Future<void> stop() async {
    _intentionalStop = true;
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    await _subscription?.cancel();
    _subscription = null;

    final socket = _socket;
    _socket = null;
    try {
      socket?.destroy();
    } catch (e) {
      debugPrint('[TcpClientTransmitter] error closing socket: $e');
    }

    setClientCount(0);
    setRunning(false);
    setStatus(TransmitterStatus.idle);
  }

  @override
  Future<SendOutcome> send(String data) => sendMultiple([data]);

  @override
  Future<SendOutcome> sendMultiple(List<String> dataList) async {
    final socket = _socket;
    if (!isRunning || socket == null) return SendOutcome.notReady;
    if (dataList.isEmpty) return SendOutcome.notReady;

    try {
      for (final data in dataList) {
        socket.add(utf8.encode(data));
      }
      await socket.flush().timeout(writeTimeout);
      recordSuccessfulSend();
      return SendOutcome.accepted;
    } catch (e) {
      debugPrint('[TcpClientTransmitter] send failed: $e');
      _handleDisconnect(socket);
      return SendOutcome.failed;
    }
  }
}
