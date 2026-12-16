import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/datagram_transmitter.dart';

/// Sends datagrams to an IPv4 multicast group.
class UdpMulticastTransmitter extends DatagramTransmitter {
  InternetAddress? _group;
  NetworkInterface? _interface;

  @override
  Future<InternetAddress> resolveTarget(AppSettings settings) async {
    final group = InternetAddress(settings.multicastGroupAddress);
    if (group.type != InternetAddressType.IPv4 || !group.isMulticast) {
      throw ArgumentError.value(
        settings.multicastGroupAddress,
        'multicastGroupAddress',
        'not an IPv4 multicast group (224.0.0.0 – 239.255.255.255)',
      );
    }
    return group;
  }

  @override
  Future<void> start(AppSettings settings) async {
    if (isRunning) return;
    final startGen = ++generation;
    setStatus(TransmitterStatus.connecting);

    if (settings.targetPort < 1 || settings.targetPort > 65535) {
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.error);
      throw InvalidPortError(settings.targetPort);
    }

    RawDatagramSocket? boundSocket;
    try {
      final group = await resolveTarget(settings);
      if (startGen != generation) return;

      final interface = await _selectInterface();
      if (startGen != generation) return;

      boundSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      if (startGen != generation) {
        boundSocket.close();
        return;
      }
      boundSocket.multicastLoopback = false;

      // Joining selects the outgoing interface on several platforms. A failure
      // here means the group cannot be reached from this host, so report it
      // instead of silently sending into the void.
      if (interface != null) {
        boundSocket.joinMulticast(group, interface);
      } else {
        boundSocket.joinMulticast(group);
      }

      _group = group;
      _interface = interface;
      targetAddress = group;
      targetPort = settings.targetPort;
      socket = boundSocket;

      setClientCount(0);
      setRunning(true);
      setStatus(TransmitterStatus.connected);
    } catch (e) {
      try {
        boundSocket?.close();
      } catch (_) {}
      if (startGen != generation) return;
      await closeSocket();
      targetAddress = null;
      _group = null;
      _interface = null;
      setRunning(false);
      setClientCount(0);
      setStatus(TransmitterStatus.error);
      rethrow;
    }
  }

  /// Prefers a real network interface over loopback, which is otherwise often
  /// the first IPv4 interface the platform reports.
  Future<NetworkInterface?> _selectInterface() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final interface in interfaces) {
        if (interface.name == 'lo' || interface.name == 'lo0') continue;
        if (interface.addresses.any((a) => !a.isLoopback)) return interface;
      }
      return interfaces.isEmpty ? null : interfaces.first;
    } catch (e) {
      debugPrint('[UdpMulticastTransmitter] interface discovery failed: $e');
      return null;
    }
  }

  @override
  Future<void> stop() async {
    generation++;
    if (socket != null && _group != null) {
      try {
        if (_interface != null) {
          socket!.leaveMulticast(_group!, _interface);
        } else {
          socket!.leaveMulticast(_group!);
        }
      } catch (e) {
        debugPrint('[UdpMulticastTransmitter] error leaving multicast: $e');
      }
    }

    await closeSocket();
    targetAddress = null;
    _group = null;
    _interface = null;
    setClientCount(0);
    setRunning(false);
    setStatus(TransmitterStatus.idle);
  }
}
