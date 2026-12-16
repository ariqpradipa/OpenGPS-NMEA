/// UDP Multicast transmitter tests.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/udp_multicast_transmitter.dart';

AppSettings _settings({
  String groupAddress = '239.255.255.250',
  int targetPort = DefaultSettings.defaultPort,
}) => AppSettings.defaults().copyWith(
  multicastGroupAddress: groupAddress,
  targetPort: targetPort,
);

void main() {
  group('UdpMulticastTransmitter', () {
    test('initial state is idle and not running', () {
      final tx = UdpMulticastTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, 0);
      expect(tx.status, TransmitterStatus.idle);
      expect(tx.resolvedTarget, isNull);
      tx.dispose();
    });

    test('stop() without start() is safe', () async {
      final tx = UdpMulticastTransmitter();
      await expectLater(tx.stop(), completes);
      tx.dispose();
    });

    test('send() without start() returns notReady', () async {
      final tx = UdpMulticastTransmitter();
      expect(await tx.send(r'$GPGGA,test*00'), SendOutcome.notReady);
      tx.dispose();
    });

    test(
      'start() with unicast address rejects and sets error status',
      () async {
        final tx = UdpMulticastTransmitter();
        final badSettings = _settings(groupAddress: '192.168.1.1');
        await expectLater(tx.start(badSettings), throwsArgumentError);
        expect(tx.status, TransmitterStatus.error);
        expect(tx.resolvedTarget, isNull);
        tx.dispose();
      },
    );

    test('start() with IPv6 multicast address rejects', () async {
      final tx = UdpMulticastTransmitter();
      final badSettings = _settings(groupAddress: 'ff02::1');
      await expectLater(tx.start(badSettings), throwsArgumentError);
      expect(tx.status, TransmitterStatus.error);
      tx.dispose();
    });

    test('start() with invalid port rejects with InvalidPortError', () async {
      final tx = UdpMulticastTransmitter();
      final badSettings = _settings(targetPort: 0);
      await expectLater(
        tx.start(badSettings),
        throwsA(isA<InvalidPortError>()),
      );
      expect(tx.status, TransmitterStatus.error);
      tx.dispose();
    });

    test('start() assigns resolvedTarget and send() accepts frames', () async {
      final tx = UdpMulticastTransmitter();
      addTearDown(() async {
        await tx.stop();
        tx.dispose();
      });

      await tx.start(_settings());
      expect(tx.isRunning, isTrue);
      expect(tx.status, TransmitterStatus.connected);
      expect(tx.resolvedTarget?.address, '239.255.255.250');

      final outcome = await tx.send('\$GPGGA,test*00\r\n');
      expect(outcome, SendOutcome.accepted);
      expect(tx.lastSuccessfulSend, isNotNull);
    });

    test('resolveTarget accepts valid IPv4 multicast range', () async {
      final tx = UdpMulticastTransmitter();
      addTearDown(tx.dispose);

      expect(
        (await tx.resolveTarget(_settings(groupAddress: '224.0.0.1'))).address,
        '224.0.0.1',
      );
      expect(
        (await tx.resolveTarget(
          _settings(groupAddress: '239.255.255.250'),
        )).address,
        '239.255.255.250',
      );
    });
  });
}
