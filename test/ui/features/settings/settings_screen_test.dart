import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/core/utils/password_hasher.dart';
import 'package:opengps_nmea/data/providers/location_provider.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/ui/features/settings/settings_screen.dart';

class _TestSettingsNotifier extends AppSettingsNotifier {
  _TestSettingsNotifier(this._settings);
  AppSettings _settings;

  @override
  AppSettings build() => _settings;

  @override
  Future<void> updateSingle(AppSettings Function(AppSettings) setter) async {
    _settings = setter(_settings);
    state = _settings;
  }

  @override
  Future<void> resetToDefaults() async {
    _settings = AppSettings.defaults();
    state = _settings;
  }
}

Widget _wrap(_TestSettingsNotifier notifier) {
  return ProviderScope(
    overrides: <Override>[appSettingsProvider.overrideWith(() => notifier)],
    child: const MaterialApp(home: SettingsScreen()),
  );
}

void main() {
  group('SettingsScreen', () {
    testWidgets('commits valid port edit when unmounted by switching method', (
      tester,
    ) async {
      final notifier = _TestSettingsNotifier(AppSettings.defaults());
      await tester.pumpWidget(_wrap(notifier));

      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Connection'));
      await tester.pumpAndSettle();

      final portRow = find.byKey(const ValueKey('socket-port'));
      await tester.ensureVisible(portRow);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(of: portRow, matching: find.byType(TextField)),
        '22222',
      );
      await tester.pump();

      // Switch to TCP Client without blurring first — unmount must commit.
      await tester.tap(find.text('TCP Client'));
      await tester.pumpAndSettle();

      expect(notifier.state.socketPort, 22222);
      expect(
        notifier.state.connectionMethodIndex,
        ConnectionMethodPreset.tcpClient,
      );
    });

    testWidgets(
      'rejects empty password on Set without removing existing lock',
      (tester) async {
        final existingHash = hashPassword('keepme', iterations: 10);
        final notifier = _TestSettingsNotifier(
          AppSettings.defaults().copyWith(passwordHash: existingHash),
        );
        await tester.pumpWidget(_wrap(notifier));

        await tester.drag(find.byType(ListView), const Offset(0, -800));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Security'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Set'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Set'));
        await tester.pumpAndSettle();

        expect(find.text('Enter a password'), findsOneWidget);
        expect(notifier.state.passwordHash, existingHash);
      },
    );

    testWidgets('prompts confirmation before removing password lock', (
      tester,
    ) async {
      final existingHash = hashPassword('keepme', iterations: 10);
      final notifier = _TestSettingsNotifier(
        AppSettings.defaults().copyWith(passwordHash: existingHash),
      );
      await tester.pumpWidget(_wrap(notifier));

      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Security'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remove Lock'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Remove Lock'));
      await tester.pumpAndSettle();
      expect(find.text('Remove password lock?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(notifier.state.passwordHash, existingHash);

      await tester.tap(find.text('Remove Lock'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(notifier.state.passwordHash, isNull);
    });

    testWidgets('shows PASHR True North toggle only when PASHR is enabled', (
      tester,
    ) async {
      final notifier = _TestSettingsNotifier(AppSettings.defaults());
      await tester.pumpWidget(_wrap(notifier));

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('NMEA Messages'));
      await tester.pumpAndSettle();

      expect(find.textContaining('PASHR True North'), findsNothing);

      final pashrTile = find.text('PASHR  (Ashtech attitude)');
      await tester.scrollUntilVisible(
        pashrTile,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(pashrTile);
      await tester.pumpAndSettle();
      await tester.tap(pashrTile);
      await tester.pumpAndSettle();

      expect(find.textContaining('PASHR True North'), findsOneWidget);
    });

    testWidgets('explains platform vertical-speed requirement for TAIP AL', (
      tester,
    ) async {
      final notifier = _TestSettingsNotifier(
        AppSettings.defaults().copyWith(protocolIndex: ProtocolPreset.taip),
      );
      await tester.pumpWidget(_wrap(notifier));

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TAIP Messages'));
      await tester.pumpAndSettle();

      expect(find.textContaining('vertical speed'), findsOneWidget);
    });
  });
}
