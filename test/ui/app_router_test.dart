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
import 'package:opengps_nmea/ui/features/profiles/connection_profiles_screen.dart';
import 'package:opengps_nmea/ui/features/settings/settings_screen.dart';

class _MutableSettingsNotifier extends AppSettingsNotifier {
  _MutableSettingsNotifier(this._settings);
  AppSettings _settings;

  @override
  AppSettings build() => _settings;

  @override
  Future<void> updateSingle(AppSettings Function(AppSettings) setter) async {
    _settings = setter(_settings);
    state = _settings;
  }
}

class _AlreadyUnlocked extends SessionNotifier {
  @override
  bool build() => true;
}

const _password = 'secret';

Widget _app({
  bool withPassword = false,
  SettingsLoadState loadState = SettingsLoadState.ready,
  _MutableSettingsNotifier? settingsNotifier,
  List<Override> overrides = const [],
}) {
  final notifier =
      settingsNotifier ??
      _MutableSettingsNotifier(
        AppSettings.defaults().copyWith(
          // Use a lower iteration count in tests so isolate PBKDF2 completes
          // quickly while still exercising the full async PBKDF2 path.
          passwordHash: withPassword
              ? hashPassword(_password, iterations: 100)
              : null,
        ),
      );

  return ProviderScope(
    overrides: <Override>[
      settingsLoadStateProvider.overrideWithValue(loadState),
      rawPositionStreamProvider.overrideWith(
        (ref) => const Stream<GpsPosition>.empty(),
      ),
      lastKnownPositionProvider.overrideWithValue(null),
      networkInfoProvider.overrideWith(
        (ref) async => const NetworkInfo(isHotspotActive: false),
      ),
      appSettingsProvider.overrideWith(() => notifier),
      ...overrides,
    ],
    child: const OpenGpsNmeaApp(),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpIsolateWork(WidgetTester tester) async {
  // Each isolate round-trip (verify, and optional rehash) completes on a real
  // worker isolate; alternate real wall-clock waits with widget pumps until
  // any in-flight loading indicator finishes.
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await _settle(tester);
}

void _backgroundAndResume(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

GoRouter _router(WidgetTester tester) {
  return GoRouter.of(tester.element(find.byType(MainScreen)));
}

void main() {
  group('settings lock routing', () {
    testWidgets('allows settings when no password is configured', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await _settle(tester);

      _router(tester).go('/settings');
      await _settle(tester);

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Settings Locked'), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets('redirects /settings to the lock screen when locked', (
      tester,
    ) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      _router(tester).go('/settings');
      await _settle(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
    });

    testWidgets('redirects /profiles to the lock screen when locked', (
      tester,
    ) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      _router(tester).go('/profiles');
      await _settle(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
      expect(find.text('Connection Profiles'), findsNothing);
    });

    testWidgets('blocks /settings while settings document is loading', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(withPassword: true, loadState: SettingsLoadState.loading),
      );
      await _settle(tester);

      _router(tester).go('/settings');
      await _settle(tester);

      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(MainScreen), findsOneWidget);
    });

    testWidgets(
      'allows settings directly from MainScreen once the session is unlocked',
      (tester) async {
        await tester.pumpWidget(
          _app(
            withPassword: true,
            overrides: [
              sessionUnlockedProvider.overrideWith(_AlreadyUnlocked.new),
            ],
          ),
        );
        await _settle(tester);

        await tester.tap(find.byIcon(Icons.settings_outlined));
        await _settle(tester);

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text('Settings Locked'), findsNothing);
      },
    );

    testWidgets(
      'unlocking from MainScreen opens Settings with a working BackButton',
      (tester) async {
        await tester.pumpWidget(_app(withPassword: true));
        await _settle(tester);

        await tester.tap(find.byIcon(Icons.settings_outlined));
        await _settle(tester);
        expect(find.text('Settings Locked'), findsOneWidget);

        await tester.enterText(find.byType(TextField), _password);
        await tester.tap(find.text('Unlock'));
        await _pumpIsolateWork(tester);

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await _settle(tester);
        expect(find.byType(MainScreen), findsOneWidget);
      },
    );

    testWidgets(
      'unlocking with the correct password opens the requested route',
      (tester) async {
        await tester.pumpWidget(_app(withPassword: true));
        await _settle(tester);

        _router(tester).go('/profiles');
        await _settle(tester);
        expect(find.text('Settings Locked'), findsOneWidget);

        await tester.enterText(find.byType(TextField), _password);
        await tester.tap(find.text('Unlock'));
        await _pumpIsolateWork(tester);

        expect(find.byType(ConnectionProfilesScreen), findsOneWidget);
      },
    );

    testWidgets('a wrong password keeps the user on the lock screen', (
      tester,
    ) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      _router(tester).go('/settings');
      await _settle(tester);

      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text('Unlock'));
      await _pumpIsolateWork(tester);

      expect(find.text('Settings Locked'), findsOneWidget);
      expect(find.text('Incorrect password'), findsOneWidget);
    });

    testWidgets(
      'Cancel on LockScreen returns cleanly to MainScreen without throwing',
      (tester) async {
        await tester.pumpWidget(_app(withPassword: true));
        await _settle(tester);

        _router(tester).go('/settings');
        await _settle(tester);
        expect(find.text('Settings Locked'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await _settle(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(MainScreen), findsOneWidget);
        expect(find.text('Settings Locked'), findsNothing);
      },
    );

    testWidgets(
      'AppLifecycleState.paused immediately relocks visible Settings and Profiles',
      (tester) async {
        await tester.pumpWidget(
          _app(
            withPassword: true,
            overrides: [
              sessionUnlockedProvider.overrideWith(_AlreadyUnlocked.new),
            ],
          ),
        );
        await _settle(tester);

        // Open Settings -> Connection Profiles via real UI buttons.
        await tester.tap(find.byIcon(Icons.settings_outlined));
        await _settle(tester);
        expect(find.byType(SettingsScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.bookmark_border));
        await _settle(tester);
        expect(find.byType(ConnectionProfilesScreen), findsOneWidget);

        // Backgrounding the app must lock and immediately hide Profiles when
        // the app resumes.
        _backgroundAndResume(tester);
        await _settle(tester);

        expect(find.text('Settings Locked'), findsOneWidget);
        expect(find.byType(ConnectionProfilesScreen), findsNothing);
      },
    );

    testWidgets(
      'setting a password keeps user in Settings and locks after pause',
      (tester) async {
        final settingsNotifier = _MutableSettingsNotifier(
          AppSettings.defaults(),
        );
        await tester.pumpWidget(_app(settingsNotifier: settingsNotifier));
        await _settle(tester);

        await tester.tap(find.byIcon(Icons.settings_outlined));
        await _settle(tester);
        expect(find.byType(SettingsScreen), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -800));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Security'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Set'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).last, 'mynewpass');
        await tester.tap(find.text('Set'));
        await _pumpIsolateWork(tester);

        // Still on SettingsScreen after setting password (session unlocked).
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(settingsNotifier.state.passwordHash, isNotNull);

        // Pausing and resuming the app relocks and redirects to LockScreen.
        _backgroundAndResume(tester);
        await _settle(tester);
        expect(find.text('Settings Locked'), findsOneWidget);
      },
    );

    testWidgets('the log stays reachable while locked', (tester) async {
      await tester.pumpWidget(_app(withPassword: true));
      await _settle(tester);

      await tester.tap(find.byIcon(Icons.terminal_outlined));
      await _settle(tester);

      expect(find.text('Sentence Log'), findsOneWidget);
    });
  });
}
