import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

/// TCP server that accepts up to [maxClients] receivers and fans out frames
/// concurrently with bounded per-client flush timeouts.
///
/// Navigation clients (OpenCPN, Aqua Map, iNavX, QtVlm) are receive-only and
/// rarely transmit bytes upstream, so healthy clients are never evicted purely
/// for send/receive silence during stationary pauses or temporary GPS loss.
/// Dead or stalled peers are detected via socket close/error events and the
/// per-client [writeTimeout].
class SocketTransmitter extends BaseTransmitter {
  SocketTransmitter({
    this.maxClients = DefaultSettings.tcpMaxClients,
    this.writeTimeout = const Duration(
      seconds: DefaultSettings.tcpWriteTimeoutSeconds,
    ),
  });

  final int maxClients;
  final Duration writeTimeout;

  ServerSocket? _serverSocket;
  final List<_ClientHandle> _clients = [];
  StreamSubscription<Socket>? _acceptSubscription;
  int _generation = 0;

  /// Actual bound port once listening (useful when binding ephemeral port `0`
  /// in tests).
  int? get boundPort => _serverSocket?.port;

  @override
  bool get tracksRecipients => true;

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;
    final startGen = ++_generation;
    setStatus(TransmitterStatus.connecting);

    final port = settings.socketPort;
    ServerSocket? bound;
    try {
      // `shared: false` so a second bind fails loudly instead of silently
      // creating a second listener on platforms that support SO_REUSEPORT.
      bound = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      if (startGen != _generation) {
        await bound.close();
        return;
      }

      _serverSocket = bound;
      _acceptSubscription = bound.listen(
        _handleClient,
        onError: (Object error) {
          if (startGen != _generation) return;
          debugPrint('[SocketTransmitter] server error: $error');
          _closeAllClients();
          setRunning(false);
          setStatus(TransmitterStatus.error);
        },
        onDone: () {
          if (startGen != _generation) return;
          _closeAllClients();
          setRunning(false);
          setStatus(TransmitterStatus.idle);
        },
      );
      setRunning(true);
      setStatus(TransmitterStatus.connected);
    } on SocketException catch (e) {
      if (startGen != _generation) return;
      setStatus(TransmitterStatus.error);
      setRunning(false);
      final code = e.osError?.errorCode;
      final osMessage = e.osError?.message ?? '';
      if (code == 48 /* EADDRINUSE macOS/iOS */ ||
          code == 98 /* EADDRINUSE Linux */ ||
          code == 10048 /* WSAEADDRINUSE Windows */ ||
          osMessage.contains('shared flag')) {
        throw PortInUseError(port, cause: e);
      }
      rethrow;
    } catch (_) {
      try {
        await bound?.close();
      } catch (_) {}
      if (startGen != _generation) return;
      setStatus(TransmitterStatus.error);
      setRunning(false);
      rethrow;
    }
  }

  void _handleClient(Socket client) {
    if (!isRunning || _clients.length >= maxClients) {
      debugPrint(
        '[SocketTransmitter] rejecting client (running=$isRunning, '
        'clients=${_clients.length}/$maxClients)',
      );
      try {
        client.destroy();
      } catch (_) {}
      return;
    }

    try {
      client.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {
      // Ignore if unsupported on the host platform.
    }

    final handle = _ClientHandle(client);
    _clients.add(handle);
    incrementClientCount();

    handle.subscription = client.listen(
      (_) {},
      onError: (Object _) => _removeClient(handle),
      onDone: () => _removeClient(handle),
      cancelOnError: true,
    );
  }

  void _removeClient(_ClientHandle handle) {
    // Only adjust the counter when the handle was actually present: onError,
    // onDone, and write failure can all fire for the same socket.
    if (!_clients.remove(handle)) return;
    decrementClientCount();
    unawaited(handle.subscription?.cancel());
    handle.subscription = null;
    try {
      handle.socket.destroy();
    } catch (e) {
      debugPrint('[SocketTransmitter] error destroying client: $e');
    }
  }

  void _closeAllClients() {
    for (final handle in List.of(_clients)) {
      _removeClient(handle);
    }
    _clients.clear();
    setClientCount(0);
  }

  @override
  Future<void> stop() async {
    _generation++;

    await _acceptSubscription?.cancel();
    _acceptSubscription = null;

    _closeAllClients();

    final server = _serverSocket;
    _serverSocket = null;
    try {
      await server?.close();
    } catch (e) {
      debugPrint('[SocketTransmitter] error closing server socket: $e');
    }

    setRunning(false);
    setStatus(TransmitterStatus.idle);
  }

  @override
  Future<SendOutcome> send(String data) => sendMultiple([data]);

  /// Writes every frame to every client concurrently with a per-client flush
  /// timeout so a single stalled peer cannot starve healthy receivers.
  @override
  Future<SendOutcome> sendMultiple(List<String> dataList) async {
    if (!isRunning) return SendOutcome.notReady;
    if (dataList.isEmpty) return SendOutcome.notReady;
    if (_clients.isEmpty) return SendOutcome.noRecipients;

    final bytesList = dataList.map(utf8.encode).toList(growable: false);
    // Snapshot so a client connecting or disconnecting during the await below
    // cannot modify the collection mid-iteration.
    final targets = List.of(_clients);

    final results = await Future.wait<bool>(
      targets.map((handle) => _writeToClient(handle, bytesList)),
    );

    final delivered = results.where((ok) => ok).length;
    if (delivered == 0) return SendOutcome.failed;
    recordSuccessfulSend();
    return SendOutcome.accepted;
  }

  Future<bool> _writeToClient(
    _ClientHandle handle,
    List<List<int>> bytesList,
  ) async {
    try {
      for (final bytes in bytesList) {
        handle.socket.add(bytes);
      }
      await handle.socket.flush().timeout(writeTimeout);
      return true;
    } catch (e) {
      debugPrint('[SocketTransmitter] error sending to client: $e');
      _removeClient(handle);
      return false;
    }
  }
}

class _ClientHandle {
  final Socket socket;
  StreamSubscription<Uint8List>? subscription;

  _ClientHandle(this.socket);
}
