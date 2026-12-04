import 'dart:io';

import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/datagram_transmitter.dart';

/// Sends datagrams to the local subnet broadcast address.
class UdpBroadcastTransmitter extends DatagramTransmitter {
  @override
  bool get enableBroadcast => true;

  @override
  Future<InternetAddress> resolveTarget(AppSettings settings) async {
    return broadcastAddressFor(settings.targetIpAddress);
  }
}

/// Computes the directed broadcast address for [address].
///
/// Accepts an explicit broadcast address (`x.x.x.255` or `255.255.255.255`)
/// unchanged, and otherwise replaces the host part assuming a `/24` subnet.
/// Dart does not expose the interface netmask, so a non-`/24` network must be
/// entered explicitly by the user. IPv6 has no broadcast address and is
/// rejected.
InternetAddress broadcastAddressFor(String address) {
  final parsed = InternetAddress(address);
  if (parsed.type != InternetAddressType.IPv4) {
    throw ArgumentError.value(
      address,
      'address',
      'UDP broadcast is only defined for IPv4',
    );
  }

  final parts = address.split('.');
  if (parts.length != 4) {
    throw ArgumentError.value(address, 'address', 'not a dotted IPv4 address');
  }

  if (address == '255.255.255.255' || parts[3] == '255') {
    return parsed;
  }

  parts[3] = '255';
  return InternetAddress(parts.join('.'));
}
