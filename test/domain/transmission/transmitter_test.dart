import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/transmission/abstract_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/socket_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/taip_udp_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/tcp_client_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/transmitter_factory.dart';
import 'package:opengps_nmea/domain/transmission/udp_broadcast_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/udp_client_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/udp_multicast_transmitter.dart';
import 'package:opengps_nmea/domain/transmission/websocket_transmitter.dart';

void main() {
  group('SocketTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = SocketTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = SocketTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });

    test('broadcasts frames to multiple connected TCP clients', () async {
      final tx = SocketTransmitter();
      addTearDown(() async {
        await tx.stop();
        tx.dispose();
      });

      await tx.start(AppSettings.defaults().copyWith(socketPort: 0));
      final port = tx.boundPort!;
      expect(tx.isRunning, isTrue);
      expect(await tx.send('\$GPGGA,0*00\r\n'), SendOutcome.noRecipients);

      final received1 = Completer<String>();
      final received2 = Completer<String>();
      final c1 = await Socket.connect(InternetAddress.loopbackIPv4, port);
      final c2 = await Socket.connect(InternetAddress.loopbackIPv4, port);
      addTearDown(() {
        c1.destroy();
        c2.destroy();
      });

      c1.listen((data) {
        if (!received1.isCompleted) received1.complete(utf8.decode(data));
      });
      c2.listen((data) {
        if (!received2.isCompleted) received2.complete(utf8.decode(data));
      });

      // Wait for accept callbacks.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(tx.connectedClientCount, 2);

      const frame = '\$GPGGA,115922.000,4825.9572,N*00\r\n';
      expect(await tx.send(frame), SendOutcome.accepted);

      expect(await received1.future.timeout(const Duration(seconds: 2)), frame);
      expect(await received2.future.timeout(const Duration(seconds: 2)), frame);

      c1.destroy();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(tx.connectedClientCount, 1);
    });

    test('enforces maxClients cap', () async {
      final tx = SocketTransmitter(maxClients: 1);
      addTearDown(() async {
        await tx.stop();
        tx.dispose();
      });

      await tx.start(AppSettings.defaults().copyWith(socketPort: 0));
      final port = tx.boundPort!;

      final c1 = await Socket.connect(InternetAddress.loopbackIPv4, port);
      final c2 = await Socket.connect(InternetAddress.loopbackIPv4, port);
      final c2Done = Completer<void>();
      c1.listen((_) {});
      c2.listen(
        (_) {},
        onDone: () {
          if (!c2Done.isCompleted) c2Done.complete();
        },
        onError: (_) {
          if (!c2Done.isCompleted) c2Done.complete();
        },
      );
      addTearDown(() {
        c1.destroy();
        c2.destroy();
      });

      await c2Done.future.timeout(const Duration(seconds: 2));
      expect(tx.connectedClientCount, 1);
    });

    test('throws PortInUseError when port is already bound', () async {
      final first = SocketTransmitter();
      final second = SocketTransmitter();
      addTearDown(() async {
        await second.stop();
        await first.stop();
        second.dispose();
        first.dispose();
      });

      await first.start(AppSettings.defaults().copyWith(socketPort: 0));
      final port = first.boundPort!;

      await expectLater(
        second.start(AppSettings.defaults().copyWith(socketPort: port)),
        throwsA(isA<PortInUseError>()),
      );
    });
  });

  group('TcpClientTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = TcpClientTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = TcpClientTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });

    test(
      'connects to loopback server, sends frames, and handles disconnect',
      () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final received = Completer<String>();
        Socket? serverPeer;
        final serverSub = server.listen((client) {
          serverPeer = client;
          client.listen((bytes) {
            if (!received.isCompleted) received.complete(utf8.decode(bytes));
          });
        });

        final tx = TcpClientTransmitter();
        addTearDown(() async {
          await tx.stop();
          tx.dispose();
          serverPeer?.destroy();
          await serverSub.cancel();
          await server.close();
        });

        await tx.start(
          AppSettings.defaults().copyWith(
            targetIpAddress: '127.0.0.1',
            targetPort: server.port,
          ),
        );
        expect(tx.isRunning, isTrue);
        expect(tx.connectedClientCount, 1);
        expect(tx.status, TransmitterStatus.connected);

        const frame = '\$GPRMC,test*00\r\n';
        expect(await tx.send(frame), SendOutcome.accepted);
        expect(
          await received.future.timeout(const Duration(seconds: 2)),
          frame,
        );

        // Peer closes connection -> transitions to reconnecting cleanly.
        final reconnecting = tx.statusStream.firstWhere(
          (s) => s == TransmitterStatus.reconnecting,
        );
        await serverPeer!.close();
        await reconnecting.timeout(const Duration(seconds: 2));
        expect(tx.isRunning, isFalse);
        expect(tx.connectedClientCount, 0);
      },
    );
  });

  group('UdpClientTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = UdpClientTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = UdpClientTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });

    test('delivers IPv4 datagrams over loopback', () async {
      final receiver = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final received = Completer<String>();
      receiver.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = receiver.receive();
          if (dg != null && !received.isCompleted) {
            received.complete(utf8.decode(dg.data));
          }
        }
      });

      final tx = UdpClientTransmitter();
      addTearDown(() async {
        await tx.stop();
        tx.dispose();
        receiver.close();
      });

      await tx.start(
        AppSettings.defaults().copyWith(
          targetIpAddress: '127.0.0.1',
          targetPort: receiver.port,
        ),
      );
      const frame = '\$GPGGA,ipv4*00\r\n';
      expect(await tx.send(frame), SendOutcome.accepted);
      expect(await received.future.timeout(const Duration(seconds: 2)), frame);
    });

    test('delivers IPv6 datagrams over loopback', () async {
      final receiver = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv6,
        0,
      );
      final received = Completer<String>();
      receiver.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = receiver.receive();
          if (dg != null && !received.isCompleted) {
            received.complete(utf8.decode(dg.data));
          }
        }
      });

      final tx = UdpClientTransmitter();
      addTearDown(() async {
        await tx.stop();
        tx.dispose();
        receiver.close();
      });

      await tx.start(
        AppSettings.defaults().copyWith(
          targetIpAddress: '::1',
          targetPort: receiver.port,
        ),
      );
      const frame = '\$GPGGA,ipv6*00\r\n';
      expect(await tx.send(frame), SendOutcome.accepted);
      expect(await received.future.timeout(const Duration(seconds: 2)), frame);
    });
  });

  group('UdpMulticastTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = UdpMulticastTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = UdpMulticastTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });
  });

  group('UdpBroadcastTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = UdpBroadcastTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = UdpBroadcastTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });
  });

  group('TaipUdpTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = TaipUdpTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = TaipUdpTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });

    test('delivers TAIP frames over loopback UDP', () async {
      final receiver = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final received = Completer<String>();
      receiver.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = receiver.receive();
          if (dg != null && !received.isCompleted) {
            received.complete(utf8.decode(dg.data));
          }
        }
      });

      final tx = TaipUdpTransmitter();
      addTearDown(() async {
        await tx.stop();
        tx.dispose();
        receiver.close();
      });

      await tx.start(
        AppSettings.defaults().copyWith(
          targetIpAddress: '127.0.0.1',
          targetPort: receiver.port,
        ),
      );
      const frame = '>RPV43162+4843262+0170045001508412;ID=D001;*06<';
      expect(await tx.send(frame), SendOutcome.accepted);
      expect(await received.future.timeout(const Duration(seconds: 2)), frame);
    });
  });

  group('WebSocketTransmitter', () {
    test('instantiates with correct initial state', () {
      final tx = WebSocketTransmitter();
      expect(tx.isRunning, isFalse);
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });

    test('stop without start is safe', () async {
      final tx = WebSocketTransmitter();
      await tx.stop();
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });

    test('fails fast with ArgumentError on malformed WebSocket URL', () async {
      final tx = WebSocketTransmitter();
      addTearDown(tx.dispose);

      await expectLater(
        tx.start(AppSettings.defaults().copyWith(websocketUrl: 'ws://')),
        throwsArgumentError,
      );
      expect(tx.status, TransmitterStatus.error);
      expect(tx.isRunning, isFalse);
    });

    test(
      'streams frames to a loopback WebSocket server and handles close',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final received = Completer<String>();
        WebSocket? serverSocket;
        final serverSub = server.listen((req) async {
          serverSocket = await WebSocketTransformer.upgrade(req);
          serverSocket!.listen((msg) {
            if (!received.isCompleted) received.complete(msg.toString());
          });
        });

        final tx = WebSocketTransmitter();
        addTearDown(() async {
          await tx.stop();
          tx.dispose();
          await serverSocket?.close();
          await serverSub.cancel();
          await server.close(force: true);
        });

        await tx.start(
          AppSettings.defaults().copyWith(
            websocketUrl: 'ws://127.0.0.1:${server.port}/gps',
          ),
        );
        expect(tx.isRunning, isTrue);
        expect(tx.connectedClientCount, 1);
        expect(tx.status, TransmitterStatus.connected);

        const frame = '\$GPGGA,ws*00\r\n';
        expect(await tx.send(frame), SendOutcome.accepted);
        expect(
          await received.future.timeout(const Duration(seconds: 2)),
          frame,
        );

        final reconnecting = tx.statusStream.firstWhere(
          (s) => s == TransmitterStatus.reconnecting,
        );
        await serverSocket!.close();
        await reconnecting.timeout(const Duration(seconds: 2));
        expect(tx.isRunning, isFalse);
      },
    );
  });

  group('createTransmitter factory', () {
    test('creates SocketTransmitter for socket preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.socket);
      expect(tx, isA<SocketTransmitter>());
      tx.dispose();
    });

    test('creates TcpClientTransmitter for tcpClient preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.tcpClient);
      expect(tx, isA<TcpClientTransmitter>());
      tx.dispose();
    });

    test('creates UdpClientTransmitter for udpClient preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.udpClient);
      expect(tx, isA<UdpClientTransmitter>());
      tx.dispose();
    });

    test('creates UdpMulticastTransmitter for udpMulticast preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.udpMulticast);
      expect(tx, isA<UdpMulticastTransmitter>());
      tx.dispose();
    });

    test('creates UdpBroadcastTransmitter for udpBroadcast preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.udpBroadcast);
      expect(tx, isA<UdpBroadcastTransmitter>());
      tx.dispose();
    });

    test('creates TaipUdpTransmitter for taipUdp preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.taipUdp);
      expect(tx, isA<TaipUdpTransmitter>());
      tx.dispose();
    });

    test('creates WebSocketTransmitter for webSocket preset', () {
      final tx = createTransmitter(ConnectionMethodPreset.webSocket);
      expect(tx, isA<WebSocketTransmitter>());
      tx.dispose();
    });

    test('fails closed for an unknown preset', () {
      expect(
        () => createTransmitter(999),
        throwsA(isA<UnsupportedConnectionMethodError>()),
      );
    });
  });

  group('BaseTransmitter', () {
    test('send before start reports notReady', () async {
      final tx = SocketTransmitter();
      expect(await tx.send('test'), SendOutcome.notReady);
      expect(tx.isRunning, isFalse);
      tx.dispose();
    });

    test('sendMultiple before start reports notReady', () async {
      final tx = SocketTransmitter();
      expect(await tx.sendMultiple(['a', 'b']), SendOutcome.notReady);
      tx.dispose();
    });

    test('an empty batch is not a successful send', () async {
      final tx = SocketTransmitter();
      expect(await tx.sendMultiple([]), SendOutcome.notReady);
      tx.dispose();
    });

    test('clientCountStream emits values', () async {
      final tx = SocketTransmitter();
      final counts = <int>[];
      tx.clientCountStream.listen(counts.add);
      tx.setClientCount(3);
      tx.setClientCount(5);
      await Future<void>.delayed(Duration.zero);
      expect(counts, [3, 5]);
      tx.dispose();
    });

    test('connectionStateStream emits values', () async {
      final tx = SocketTransmitter();
      final states = <bool>[];
      tx.connectionStateStream.listen(states.add);
      tx.setRunning(true);
      tx.setRunning(false);
      await Future<void>.delayed(Duration.zero);
      expect(states, [true, false]);
      tx.dispose();
    });

    test('incrementClientCount works', () {
      final tx = SocketTransmitter();
      tx.setClientCount(0);
      tx.incrementClientCount();
      expect(tx.connectedClientCount, equals(1));
      tx.dispose();
    });

    test('decrementClientCount does not go below zero', () {
      final tx = SocketTransmitter();
      tx.setClientCount(0);
      tx.decrementClientCount();
      expect(tx.connectedClientCount, equals(0));
      tx.dispose();
    });
  });

  group('DatagramTransmitter', () {
    test('does not invent a recipient count', () {
      final tx = UdpClientTransmitter();
      expect(tx.tracksRecipients, isFalse);
      expect(tx.connectedClientCount, 0);
      tx.dispose();
    });
  });

  group('broadcastAddressFor', () {
    test('derives the directed broadcast for a /24', () {
      expect(broadcastAddressFor('192.168.1.10').address, '192.168.1.255');
    });

    test('keeps an explicit broadcast address', () {
      expect(broadcastAddressFor('192.168.1.255').address, '192.168.1.255');
      expect(broadcastAddressFor('255.255.255.255').address, '255.255.255.255');
    });

    test('rejects IPv6', () {
      expect(
        () => broadcastAddressFor('ff02::1'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects a malformed address', () {
      expect(
        () => broadcastAddressFor('not-an-address'),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
