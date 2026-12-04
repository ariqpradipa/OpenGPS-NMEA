import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

/// Streams frames to a WebSocket endpoint.
class WebSocketTransmitter extends BaseTransmitter {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  AppSettings? _currentSettings;
  bool _intentionalStop = false;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  int _generation = 0;

  static const Duration _handshakeTimeout = Duration(seconds: 10);
  static const Duration _initialReconnectDelay = Duration(seconds: 1);
  static const Duration _maxReconnectDelay = Duration(seconds: 30);

  @override
  bool get tracksRecipients => true;

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;

    _currentSettings = settings;
    _intentionalStop = false;
    _reconnectAttempts = 0;
    final generation = ++_generation;
    await _connect(settings, generation);
  }

  Future<void> _connect(AppSettings settings, int generation) async {
    if (_intentionalStop || generation != _generation) return;
    setStatus(TransmitterStatus.connecting);

    final url = _buildWebSocketUrl(settings);
    WebSocketChannel? channel;
    try {
      channel = WebSocketChannel.connect(Uri.parse(url));
      // `connect` is lazy: without awaiting `ready` the handshake could still
      // fail after we reported success.
      await channel.ready.timeout(_handshakeTimeout);
    } catch (e) {
      // Close a channel that was created but never became usable, so a timed
      // out handshake does not leak a connection attempt.
      try {
        await channel?.sink.close();
      } catch (_) {
        // Already closed or never opened; nothing else to do.
      }
      if (generation != _generation || _intentionalStop) return;
      debugPrint('[WebSocketTransmitter] connection to $url failed: $e');
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.reconnecting);
      _scheduleReconnect(generation);
      return;
    }

    if (_intentionalStop || generation != _generation) {
      await channel.sink.close();
      return;
    }

    final connected = channel;
    _channel = connected;
    _reconnectAttempts = 0;
    setRunning(true);
    setClientCount(1);
    setStatus(TransmitterStatus.connected);

    _subscription = connected.stream.listen(
      (_) {},
      onError: (Object _) => _handleDisconnect(connected),
      onDone: () => _handleDisconnect(connected),
      cancelOnError: true,
    );
  }

  String _buildWebSocketUrl(AppSettings settings) {
    final urlString = settings.websocketUrl;
    if (urlString != null && urlString.isNotEmpty) {
      if (!urlString.startsWith('ws://') && !urlString.startsWith('wss://')) {
        return 'ws://$urlString';
      }
      return urlString;
    }
    final host = settings.targetIpAddress;
    // IPv6 literals must be bracketed inside a URI.
    final authority = host.contains(':') ? '[$host]' : host;
    return 'ws://$authority:${settings.websocketPort}';
  }

  void _handleDisconnect(WebSocketChannel channel) {
    if (_intentionalStop) return;
    if (!identical(channel, _channel)) return;

    _channel = null;
    _subscription?.cancel();
    _subscription = null;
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
        (1 << _reconnectAttempts.clamp(0, 5));
    final delay = Duration(milliseconds: delayMs);
    final cappedDelay = delay > _maxReconnectDelay ? _maxReconnectDelay : delay;

    _reconnectTimer = Timer(cappedDelay, () {
      if (_intentionalStop ||
          generation != _generation ||
          _currentSettings == null) {
        return;
      }
      _reconnectAttempts++;
      _connect(_currentSettings!, generation);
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

    final channel = _channel;
    _channel = null;
    try {
      await channel?.sink.close();
    } catch (e) {
      debugPrint('[WebSocketTransmitter] error closing channel: $e');
    }

    setClientCount(0);
    setRunning(false);
    setStatus(TransmitterStatus.idle);
  }

  @override
  Future<SendOutcome> send(String data) async {
    final channel = _channel;
    if (!isRunning || channel == null) return SendOutcome.notReady;

    try {
      channel.sink.add(data);
      recordSuccessfulSend();
      // Local acceptance only; a WebSocket sink provides no delivery ack.
      return SendOutcome.accepted;
    } catch (e) {
      debugPrint('[WebSocketTransmitter] send failed: $e');
      _handleDisconnect(channel);
      return SendOutcome.failed;
    }
  }
}
