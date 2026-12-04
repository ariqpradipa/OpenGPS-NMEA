import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:opengps_nmea/core/utils/password_hasher.dart';
import 'package:opengps_nmea/data/providers/location_provider.dart';
import 'package:opengps_nmea/data/providers/session_provider.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/models/network_info.dart';
import 'package:opengps_nmea/ui/app.dart';
import 'package:opengps_nmea/ui/features/main/main_screen.dart';

class _FakeSettingsNotifier extends AppSettingsNotifier {
  _FakeSettingsNotifier(this._settings);
  final AppSettings _settings;

  @override
  AppSettings build() => _settings;
}

class _AlreadyUnlocked extends SessionNotifier {
  @override
  bool build() => true;
}

const _password = 'secret';

Widget _app({bool withPassword = false, List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: <Override>[
      settingsLoadStateProvider.overrideWithValue(SettingsLoadState.ready),
      rawPositionStreamProvider.overrideWith(
        (ref) => const Stream<GpsPosition>.empty(),
      ),
      lastKnownPositionProvider.overrideWithValue(null),
      networkInfoProvider.overrideWith(
        (ref) async => const NetworkInfo(isHotspotActive: false),
      ),
      appSettingsProvider.overrideWith(
        () => _FakeSettingsNotifier(
          AppSettings.defaults().copyWith(
            passwordHash: withPassword ? hashPassword(_password) : null,
          ),
        ),
      ),
      ...overrides,
    ],
    child: const OpenGpsNmeaApp(),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<GoRouter> _router(WidgetTester tester) async {
  return GoRouter.of(tester.element(find.byType(MainScreen)));
}

void main() {
  group('settings lock routing', () {
    testWidgets('allows settings when no password is configured', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await _settle(tester);

      (await _router(tester)).go('/settings');
      await _settle(tester);

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Settings Locked'), findsNothing);
    });

    testWidgets('redirects /settings to the lock screen when locked', (
      tester,
    ) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      (await _router(tester)).go('/settings');
      await _settle(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
    });

    testWidgets('redirects /profiles to the lock screen when locked', (
      tester,
    ) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      (await _router(tester)).go('/profiles');
      await _settle(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
      expect(find.text('Connection Profiles'), findsNothing);
    });

    testWidgets('allows settings once the session is unlocked', (tester) async {
      await tester.pumpWidget(
        _app(
          withPassword: true,
          overrides: [
            sessionUnlockedProvider.overrideWith(_AlreadyUnlocked.new),
          ],
        ),
      );
      await _settle(tester);

      (await _router(tester)).go('/settings');
      await _settle(tester);

      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets(
      'unlocking with the correct password opens the requested route',
      (tester) async {
        await tester.pumpWidget(_app(withPassword: true));
        await _settle(tester);

        (await _router(tester)).go('/profiles');
        await _settle(tester);
        expect(find.text('Settings Locked'), findsOneWidget);

        await tester.enterText(find.byType(TextField), _password);
        await tester.tap(find.text('Unlock'));
        await _settle(tester);

        expect(find.text('Connection Profiles'), findsOneWidget);
      },
    );

    testWidgets('a wrong password keeps the user on the lock screen', (
      tester,
    ) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      (await _router(tester)).go('/settings');
      await _settle(tester);

      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text('Unlock'));
      await _settle(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
      expect(find.text('Incorrect password'), findsOneWidget);
    });

    testWidgets('relocking the session protects the routes again', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          withPassword: true,
          overrides: [
            sessionUnlockedProvider.overrideWith(_AlreadyUnlocked.new),
          ],
        ),
      );
      await _settle(tester);

      // AppLifecycleState.paused triggers this in OpenGpsNmeaApp; the same
      // state transition is exercised directly here.
      ProviderScope.containerOf(
        tester.element(find.byType(MainScreen)),
      ).read(sessionUnlockedProvider.notifier).lock();
      await _settle(tester);

      (await _router(tester)).go('/settings');
      await _settle(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
    });

    testWidgets('the log stays reachable while locked', (tester) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      (await _router(tester)).go('/log');
      await _settle(tester);

      expect(find.text('Sentence Log'), findsOneWidget);
    });
  });
}
