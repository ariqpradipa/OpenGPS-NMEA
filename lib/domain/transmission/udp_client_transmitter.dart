import 'dart:io';

import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/datagram_transmitter.dart';

/// Sends datagrams to a single remote endpoint.
class UdpClientTransmitter extends DatagramTransmitter {
  @override
  Future<InternetAddress> resolveTarget(AppSettings settings) async {
    return InternetAddress(settings.targetIpAddress);
  }
}
