import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

/// Streams frames to a WebSocket endpoint.
class WebSocketTransmitter extends BaseTransmitter {
  WebSocketTransmitter({this.handshakeTimeout = const Duration(seconds: 10)});

  final Duration handshakeTimeout;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  AppSettings? _currentSettings;
  bool _intentionalStop = false;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  int _generation = 0;

  static const Duration _initialReconnectDelay = Duration(seconds: 1);
  static const Duration _maxReconnectDelay = Duration(seconds: 30);

  @override
  bool get tracksRecipients => true;

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;

    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    // Validate the target URI synchronously so permanently malformed URLs fail
    // fast instead of entering an endless reconnect loop.
    _parseWebSocketUri(settings);

    _currentSettings = settings;
    _intentionalStop = false;
    _reconnectAttempts = 0;
    final generation = ++_generation;
    await _connect(settings, generation);
  }

  Future<void> _connect(AppSettings settings, int generation) async {
    if (_intentionalStop || generation != _generation) return;
    setStatus(TransmitterStatus.connecting);

    final Uri uri;
    try {
      uri = _parseWebSocketUri(settings);
    } catch (_) {
      if (generation != _generation || _intentionalStop) return;
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.error);
      return;
    }

    WebSocketChannel? channel;
    try {
      channel = WebSocketChannel.connect(uri);
      // `connect` is lazy: without awaiting `ready` the handshake could still
      // fail after we reported success.
      await channel.ready.timeout(handshakeTimeout);
    } catch (e) {
      // Close a channel that was created but never became usable, so a timed
      // out handshake does not leak a connection attempt.
      await _safeCloseChannel(channel);
      if (generation != _generation || _intentionalStop) return;
      debugPrint('[WebSocketTransmitter] connection to $uri failed: $e');
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.reconnecting);
      _scheduleReconnect(generation);
      return;
    }

    if (_intentionalStop || generation != _generation) {
      await _safeCloseChannel(channel);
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

  Uri _parseWebSocketUri(AppSettings settings) {
    final url = _buildWebSocketUrl(settings);
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme.toLowerCase() != 'ws' &&
            uri.scheme.toLowerCase() != 'wss') ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
      setStatus(TransmitterStatus.error);
      throw ArgumentError.value(
        url,
        'websocketUrl',
        'must be a valid ws:// or wss:// URL with a host',
      );
    }
    return uri;
  }

  String _buildWebSocketUrl(AppSettings settings) {
    final urlString = settings.websocketUrl?.trim();
    if (urlString != null && urlString.isNotEmpty) {
      final lower = urlString.toLowerCase();
      if (!lower.startsWith('ws://') && !lower.startsWith('wss://')) {
        return 'ws://$urlString';
      }
      return urlString;
    }
    final host = settings.targetIpAddress.trim();
    final String authority;
    if (host.startsWith('[') && host.endsWith(']')) {
      authority = host;
    } else if (host.contains(':')) {
      // IPv6 literals must be bracketed and zone IDs percent-encoded (RFC 6874).
      authority = '[${host.replaceAll('%', '%25')}]';
    } else {
      authority = host;
    }
    return 'ws://$authority:${settings.websocketPort}';
  }

  void _handleDisconnect(WebSocketChannel channel) {
    if (_intentionalStop) return;
    if (!identical(channel, _channel)) return;

    _channel = null;
    final sub = _subscription;
    _subscription = null;
    unawaited(sub?.cancel());
    unawaited(_safeCloseChannel(channel));

    setRunning(false);
    setClientCount(0);
    setStatus(TransmitterStatus.reconnecting);
    _scheduleReconnect(_generation);
  }

  Future<void> _safeCloseChannel(WebSocketChannel? channel) async {
    if (channel == null) return;
    try {
      await channel.sink.close();
    } catch (e) {
      debugPrint('[WebSocketTransmitter] error closing channel: $e');
    }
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

    final channel = _channel;
    _channel = null;
    await _safeCloseChannel(channel);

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
