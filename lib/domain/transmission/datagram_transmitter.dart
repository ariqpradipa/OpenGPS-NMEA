import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';

/// Shared implementation for UDP senders.
///
/// Every datagram transport is a sender only: it binds an ephemeral local
/// port and writes to a resolved [target]. There is no way to know how many
/// receivers exist, so [tracksRecipients] stays false and the client count is
/// always zero rather than a fabricated `1`.
abstract class DatagramTransmitter extends BaseTransmitter {
  @protected
  RawDatagramSocket? socket;

  @protected
  InternetAddress? targetAddress;

  @protected
  int targetPort = 0;

  /// Whether this transport needs broadcast permissions on the socket.
  bool get enableBroadcast => false;

  /// Resolves the destination address for [settings].
  Future<InternetAddress> resolveTarget(AppSettings settings);

  InternetAddress? get resolvedTarget => targetAddress;

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;
    setStatus(TransmitterStatus.connecting);

    try {
      targetAddress = await resolveTarget(settings);
      targetPort = settings.targetPort;
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket!.broadcastEnabled = enableBroadcast;
      setClientCount(0);
      setRunning(true);
      setStatus(TransmitterStatus.connected);
    } catch (e) {
      await closeSocket();
      targetAddress = null;
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.error);
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    await closeSocket();
    targetAddress = null;
    setClientCount(0);
    setRunning(false);
    setStatus(TransmitterStatus.idle);
  }

  @override
  Future<SendOutcome> send(String data) async {
    final socket = this.socket;
    final target = targetAddress;
    if (!isRunning || socket == null || target == null) {
      return SendOutcome.notReady;
    }

    try {
      final sent = socket.send(utf8.encode(data), target, targetPort);
      if (sent <= 0) {
        debugPrint(
          '[$runtimeType] send returned $sent (packet likely dropped)',
        );
        return SendOutcome.failed;
      }
      recordSuccessfulSend();
      // Local acceptance: a datagram has no delivery acknowledgement.
      return SendOutcome.accepted;
    } catch (e) {
      debugPrint('[$runtimeType] send failed: $e');
      return SendOutcome.failed;
    }
  }

  @protected
  Future<void> closeSocket() async {
    try {
      socket?.close();
    } catch (e) {
      debugPrint('[$runtimeType] error closing socket: $e');
    }
    socket = null;
  }
}
