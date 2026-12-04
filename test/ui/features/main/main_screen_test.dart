import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:opengps_nmea/core/errors/app_errors.dart';
import 'package:opengps_nmea/data/providers/location_provider.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/gps_position.dart';
import 'package:opengps_nmea/domain/models/network_info.dart';
import 'package:opengps_nmea/ui/core/theme/app_theme.dart';
import 'package:opengps_nmea/ui/features/main/main_screen.dart';

// ── Harness ───────────────────────────────────────────────────────────────────

Widget _wrap(
  Widget child, {
  List<Override> overrides = const [],
  Stream<GpsPosition> locationStream = const Stream<GpsPosition>.empty(),
  SettingsLoadState loadState = SettingsLoadState.ready,
}) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const Scaffold(body: Text('Settings')),
      ),
      GoRoute(
        path: '/log',
        builder: (_, _) => const Scaffold(body: Text('Log')),
      ),
      GoRoute(
        path: '/lock',
        builder: (_, _) => const Scaffold(body: Text('Lock')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      rawPositionStreamProvider.overrideWith((ref) => locationStream),
      settingsLoadStateProvider.overrideWithValue(loadState),
      ...overrides,
    ],
    child: MaterialApp.router(
      theme: AppTheme.lowContrast,
      routerConfig: router,
    ),
  );
}

/// Pumps the screen and lets the settings document resolve.
Future<void> _pumpMain(
  WidgetTester tester, {
  GpsPosition? position,
  String? passwordHash,
  Stream<GpsPosition> locationStream = const Stream<GpsPosition>.empty(),
  SettingsLoadState loadState = SettingsLoadState.ready,
}) async {
  await tester.pumpWidget(
    _wrap(
      const MainScreen(),
      locationStream: locationStream,
      loadState: loadState,
      overrides: [
        lastKnownPositionProvider.overrideWithValue(position),
        networkInfoProvider.overrideWith(
          (ref) async => const NetworkInfo(isHotspotActive: false),
        ),
        appSettingsProvider.overrideWith(
          () => _FakeSettingsNotifier(
            AppSettings.defaults().copyWith(passwordHash: passwordHash),
          ),
        ),
      ],
    ),
  );
  await tester.pump();
  await tester.pump();
}

GpsPosition _validPos({
  DateTime? timestamp,
  bool isMocked = false,
  bool hasFix = true,
}) => GpsPosition(
  latitude: 48.43262,
  longitude: 17.0045,
  altitude: 100.0,
  speed: 5.0,
  heading: 90.0,
  accuracy: 5.0,
  timestamp: timestamp ?? DateTime.now(),
  hasFix: hasFix,
  isMocked: isMocked,
);

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  group('MainScreen', () {
    testWidgets('shows app title', (tester) async {
      await _pumpMain(tester);
      expect(find.text('OpenGPS-NMEA'), findsOneWidget);
    });

    testWidgets('shows No Fix when position is null', (tester) async {
      await _pumpMain(tester);
      expect(find.text('No Fix'), findsOneWidget);
    });

    testWidgets('shows coordinates when a position is available', (
      tester,
    ) async {
      await _pumpMain(tester, position: _validPos());

      expect(find.text('No Fix'), findsNothing);
      expect(find.textContaining('48°'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
    });

    testWidgets('marks an old position as stale instead of current', (
      tester,
    ) async {
      await _pumpMain(
        tester,
        position: _validPos(
          timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      );

      expect(find.text('Stale'), findsOneWidget);
      expect(find.textContaining('no longer current'), findsOneWidget);
    });

    testWidgets('labels a position that is too inaccurate to publish', (
      tester,
    ) async {
      await _pumpMain(tester, position: _validPos(hasFix: false));

      expect(find.text('No fix'), findsOneWidget);
      expect(find.textContaining('too inaccurate'), findsOneWidget);
    });

    testWidgets('labels a simulated position', (tester) async {
      await _pumpMain(tester, position: _validPos(isMocked: true));

      expect(find.text('Mock'), findsOneWidget);
      expect(
        find.textContaining('Mock location', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('explains a denied permission through the stream error', (
      tester,
    ) async {
      await _pumpMain(
        tester,
        locationStream: Stream<GpsPosition>.error(
          const LocationPermissionDeniedError(),
        ),
      );

      expect(find.textContaining('Location permission denied'), findsOneWidget);
    });

    testWidgets('shows a spinner while settings are loading', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MainScreen(),
          loadState: SettingsLoadState.loading,
          overrides: [
            lastKnownPositionProvider.overrideWithValue(null),
            networkInfoProvider.overrideWith(
              (ref) async => const NetworkInfo(isHotspotActive: false),
            ),
            appSettingsProvider.overrideWith(
              () => _FakeSettingsNotifier(AppSettings.defaults()),
            ),
          ],
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Status'), findsNothing);
    });

    testWidgets('offers a retry when settings cannot be loaded', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MainScreen(),
          loadState: SettingsLoadState.failed,
          overrides: [
            lastKnownPositionProvider.overrideWithValue(null),
            networkInfoProvider.overrideWith(
              (ref) async => const NetworkInfo(isHotspotActive: false),
            ),
            appSettingsProvider.overrideWith(
              () => _FakeSettingsNotifier(AppSettings.defaults()),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Settings could not be loaded'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('opens settings directly when no password is configured', (
      tester,
    ) async {
      await _pumpMain(tester);

      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets('routes through the lock screen when a password is set', (
      tester,
    ) async {
      await _pumpMain(tester, passwordHash: 'abc123');

      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Lock'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
    });
  });
}

class _FakeSettingsNotifier extends AppSettingsNotifier {
  final AppSettings _settings;
  _FakeSettingsNotifier(this._settings);

  @override
  AppSettings build() => _settings;
}
