import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

/// TCP server that accepts any number of receivers.
class SocketTransmitter extends BaseTransmitter {
  ServerSocket? _serverSocket;
  final List<_ClientHandle> _clients = [];
  StreamSubscription<Socket>? _acceptSubscription;
  Timer? _keepaliveTimer;

  /// Clients are only evicted after this much silence. It is derived from the
  /// transmit interval so that a 30-minute update frequency cannot be mistaken
  /// for a dead connection.
  Duration _idleTimeout = const Duration(minutes: 5);

  @override
  bool get tracksRecipients => true;

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;
    setStatus(TransmitterStatus.connecting);

    final port = settings.socketPort;
    final interval = TransmissionFrequencyPreset.fromIndex(
      settings.frequencyIndex,
    );
    _idleTimeout = interval > const Duration(minutes: 5)
        ? interval * 3
        : const Duration(minutes: 5);

    try {
      // `shared: false` so a second bind fails loudly instead of silently
      // creating a second listener on platforms that support SO_REUSEPORT.
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      _acceptSubscription = _serverSocket!.listen(
        _handleClient,
        onError: (Object error) {
          debugPrint('[SocketTransmitter] server error: $error');
          setRunning(false);
          setStatus(TransmitterStatus.error);
        },
        onDone: () {
          setRunning(false);
          setStatus(TransmitterStatus.idle);
        },
      );
      _startKeepalive();
      setRunning(true);
      setStatus(TransmitterStatus.connected);
    } on SocketException catch (e) {
      setStatus(TransmitterStatus.error);
      setRunning(false);
      final code = e.osError?.errorCode;
      if (code == 48 /* EADDRINUSE macOS/iOS */ ||
          code == 98 /* EADDRINUSE Linux */ ||
          code == 10048 /* WSAEADDRINUSE Windows */ ) {
        throw PortInUseError(port, cause: e);
      }
      rethrow;
    }
  }

  void _handleClient(Socket client) {
    final handle = _ClientHandle(client, DateTime.now());
    _clients.add(handle);
    incrementClientCount();

    client.listen(
      (_) => handle.lastActivity = DateTime.now(),
      onError: (Object _) => _removeClient(handle),
      onDone: () => _removeClient(handle),
      cancelOnError: true,
    );
  }

  void _removeClient(_ClientHandle handle) {
    // Only adjust the counter when the handle was actually present: onError
    // and onDone can both fire for the same socket.
    if (!_clients.remove(handle)) return;
    decrementClientCount();
    try {
      handle.socket.destroy();
    } catch (e) {
      debugPrint('[SocketTransmitter] error destroying client: $e');
    }
  }

  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(
      const Duration(seconds: DefaultSettings.tcpKeepaliveSeconds),
      (_) => _evictIdleClients(),
    );
  }

  void _evictIdleClients() {
    final now = DateTime.now();
    // Snapshot first: _removeClient mutates _clients.
    final stale = _clients
        .where((h) => now.difference(h.lastActivity) > _idleTimeout)
        .toList();
    for (final handle in stale) {
      debugPrint(
        '[SocketTransmitter] evicting idle client after '
        '${now.difference(handle.lastActivity).inSeconds}s',
      );
      _removeClient(handle);
    }
  }

  @override
  Future<void> stop() async {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = null;

    await _acceptSubscription?.cancel();
    _acceptSubscription = null;

    // Snapshot because _removeClient mutates the list.
    for (final handle in List.of(_clients)) {
      _removeClient(handle);
    }
    _clients.clear();
    setClientCount(0);

    await _serverSocket?.close();
    _serverSocket = null;
    setRunning(false);
    setStatus(TransmitterStatus.idle);
  }

  @override
  Future<SendOutcome> send(String data) => sendMultiple([data]);

  /// Writes every frame to every client, then flushes each socket once.
  @override
  Future<SendOutcome> sendMultiple(List<String> dataList) async {
    if (!isRunning) return SendOutcome.notReady;
    if (dataList.isEmpty) return SendOutcome.notReady;
    if (_clients.isEmpty) return SendOutcome.noRecipients;

    final bytesList = dataList.map(utf8.encode).toList();
    // Snapshot so a client connecting or disconnecting during the await below
    // cannot modify the collection mid-iteration.
    final targets = List.of(_clients);
    var delivered = 0;

    for (final handle in targets) {
      try {
        for (final bytes in bytesList) {
          handle.socket.add(bytes);
        }
        await handle.socket.flush();
        handle.lastActivity = DateTime.now();
        delivered++;
      } catch (e) {
        debugPrint('[SocketTransmitter] error sending to client: $e');
        _removeClient(handle);
      }
    }

    if (delivered == 0) return SendOutcome.failed;
    recordSuccessfulSend();
    return SendOutcome.accepted;
  }
}

class _ClientHandle {
  final Socket socket;
  DateTime lastActivity;

  _ClientHandle(this.socket, this.lastActivity);
}
