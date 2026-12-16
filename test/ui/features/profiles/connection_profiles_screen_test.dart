import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/data/providers/location_provider.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/connection_profile.dart';
import 'package:opengps_nmea/ui/features/profiles/connection_profiles_screen.dart';

class _FakeProfilesNotifier extends ConnectionProfilesNotifier {
  _FakeProfilesNotifier(this._initial);

  final List<ConnectionProfile> _initial;
  final List<ConnectionProfile> saved = [];

  @override
  List<ConnectionProfile> build() => _initial;

  @override
  Future<void> saveProfile(ConnectionProfile profile) async {
    saved.add(profile);
    state = [...state, profile];
  }

  @override
  Future<void> deleteProfile(String id) async {
    state = state.where((p) => p.id != id).toList();
  }
}

class _NoopSettingsNotifier extends AppSettingsNotifier {
  @override
  AppSettings build() => AppSettings.defaults();
}

Widget _wrap(_FakeProfilesNotifier notifier) {
  return ProviderScope(
    overrides: <Override>[
      connectionProfilesProvider.overrideWith(() => notifier),
      appSettingsProvider.overrideWith(_NoopSettingsNotifier.new),
    ],
    child: const MaterialApp(home: ConnectionProfilesScreen()),
  );
}

ConnectionProfile _profile({
  required int method,
  int targetPort = 11123,
  int socketPort = 11123,
  int websocketPort = 8080,
  String? websocketUrl,
  String multicast = DefaultSettings.defaultMulticastAddress,
}) => ConnectionProfile(
  id: 'p1',
  name: 'Boat',
  connectionMethodIndex: method,
  targetIpAddress: '192.168.1.20',
  targetPort: targetPort,
  multicastGroupAddress: multicast,
  socketPort: socketPort,
  websocketPort: websocketPort,
  websocketUrl: websocketUrl,
  taipDeviceId: 'D001',
);

void main() {
  group('describeProfileEndpoint', () {
    test('shows the listening port for a server profile', () {
      expect(
        describeProfileEndpoint(
          _profile(method: ConnectionMethodPreset.socket, socketPort: 10110),
        ),
        contains('10110'),
      );
    });

    test('shows group and port for multicast', () {
      expect(
        describeProfileEndpoint(
          _profile(
            method: ConnectionMethodPreset.udpMulticast,
            targetPort: 9876,
          ),
        ),
        contains('239.255.255.250:9876'),
      );
    });

    test('shows the URL for a WebSocket profile', () {
      expect(
        describeProfileEndpoint(
          _profile(
            method: ConnectionMethodPreset.webSocket,
            websocketUrl: 'wss://example.test/ws',
          ),
        ),
        contains('wss://example.test/ws'),
      );
    });

    test('falls back to host and port when no URL is set', () {
      expect(
        describeProfileEndpoint(
          _profile(
            method: ConnectionMethodPreset.webSocket,
            websocketPort: 8081,
          ),
        ),
        contains('192.168.1.20:8081'),
      );
    });
  });

  group('profile editor', () {
    testWidgets('saves the listening port for a server profile', (
      tester,
    ) async {
      final notifier = _FakeProfilesNotifier(const []);
      await tester.pumpWidget(_wrap(notifier));

      await tester.tap(find.byTooltip('New profile'));
      await tester.pumpAndSettle();

      // Fields: name, then the method-specific "Listening Port".
      await tester.enterText(find.byType(TextFormField).at(0), 'Boat');
      await tester.enterText(find.byType(TextFormField).at(1), '10110');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(notifier.saved, hasLength(1));
      final saved = notifier.saved.single;
      expect(saved.name, 'Boat');
      expect(saved.connectionMethodIndex, ConnectionMethodPreset.socket);
      expect(
        saved.socketPort,
        10110,
        reason: 'the entered port must land in socketPort, not targetPort',
      );
    });

    testWidgets('saves the target port for a client profile', (tester) async {
      final notifier = _FakeProfilesNotifier(const []);
      await tester.pumpWidget(_wrap(notifier));

      await tester.tap(find.byTooltip('New profile'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Socket (TCP Server)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TCP Client').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Relay');
      await tester.enterText(find.byType(TextFormField).at(1), '192.168.1.50');
      await tester.enterText(find.byType(TextFormField).at(2), '4242');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = notifier.saved.single;
      expect(saved.connectionMethodIndex, ConnectionMethodPreset.tcpClient);
      expect(saved.targetIpAddress, '192.168.1.50');
      expect(saved.targetPort, 4242);
    });

    testWidgets('saves the WebSocket URL and port', (tester) async {
      final notifier = _FakeProfilesNotifier(const []);
      await tester.pumpWidget(_wrap(notifier));

      await tester.tap(find.byTooltip('New profile'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Socket (TCP Server)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('WebSocket').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Dashboard');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'ws://10.0.0.2:9000',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = notifier.saved.single;
      expect(saved.connectionMethodIndex, ConnectionMethodPreset.webSocket);
      expect(saved.websocketUrl, 'ws://10.0.0.2:9000');
    });

    testWidgets('rejects an invalid name', (tester) async {
      final notifier = _FakeProfilesNotifier(const []);
      await tester.pumpWidget(_wrap(notifier));

      await tester.tap(find.byTooltip('New profile'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(notifier.saved, isEmpty);
      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('lists saved profiles', (tester) async {
      final notifier = _FakeProfilesNotifier([
        _profile(method: ConnectionMethodPreset.socket, socketPort: 10110),
      ]);
      await tester.pumpWidget(_wrap(notifier));
      await tester.pumpAndSettle();

      expect(find.text('Boat'), findsOneWidget);
      expect(find.textContaining('10110'), findsOneWidget);
    });

    testWidgets(
      'does not crash when switching methods after clearing a hidden port',
      (tester) async {
        final notifier = _FakeProfilesNotifier(const []);
        await tester.pumpWidget(_wrap(notifier));

        await tester.tap(find.byTooltip('New profile'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).at(0), 'Switched');
        await tester.enterText(find.byType(TextFormField).at(1), '');

        // Switch from Socket to TCP Client, hiding the empty Listening Port.
        await tester.tap(find.text('Socket (TCP Server)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('TCP Client').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(notifier.saved, hasLength(1));
        expect(notifier.saved.single.socketPort, DefaultSettings.defaultPort);
      },
    );

    testWidgets('rejects IPv6 address for UDP Broadcast profile', (
      tester,
    ) async {
      final notifier = _FakeProfilesNotifier(const []);
      await tester.pumpWidget(_wrap(notifier));

      await tester.tap(find.byTooltip('New profile'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Socket (TCP Server)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('UDP Broadcast').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'BadBcast');
      await tester.enterText(find.byType(TextFormField).at(1), '::1');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(notifier.saved, isEmpty);
      expect(find.textContaining('IPv4'), findsOneWidget);
    });
  });
}
