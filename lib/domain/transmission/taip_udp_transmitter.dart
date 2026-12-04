import 'dart:io';

import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/datagram_transmitter.dart';

/// Sends datagrams to a single remote endpoint.
///
/// The protocol is selected independently of the transport, so this behaves
/// exactly like [UdpClientTransmitter]; it exists as a labelled preset because
/// TAIP receivers are commonly configured as "TAIP over UDP".
class TaipUdpTransmitter extends DatagramTransmitter {
  @override
  Future<InternetAddress> resolveTarget(AppSettings settings) async {
    return InternetAddress(settings.targetIpAddress);
  }
}
