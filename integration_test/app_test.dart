import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:opengps_nmea/main.dart' as app;

/// End-to-end smoke tests. Run on a device or emulator:
///
/// ```
/// flutter test integration_test -d <device-id>
/// ```
///
/// These tests exercise the real plugins, so they are intentionally thin:
/// anything protocol-related is covered by the unit suite.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> launch(WidgetTester tester) async {
    app.main();
    // First frame plus the settings document load.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  group('App navigation', () {
    testWidgets('launches and shows the main screen', (tester) async {
      await launch(tester);
      expect(find.text('OpenGPS-NMEA'), findsOneWidget);
      expect(find.text('Position'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
    });

    testWidgets('opens settings from the app bar', (tester) async {
      await launch(tester);

      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('General'), findsOneWidget);
      expect(find.text('NMEA Messages'), findsOneWidget);
      expect(find.text('Connection'), findsOneWidget);
      expect(find.text('Network'), findsOneWidget);
    });

    testWidgets('opens the sentence log', (tester) async {
      await launch(tester);

      await tester.tap(find.byIcon(Icons.terminal_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Sentence Log'), findsOneWidget);
    });
  });

  group('Transmission toggle', () {
    testWidgets('starts and stops the default TCP server', (tester) async {
      await launch(tester);

      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Active'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Off'), findsOneWidget);
    });
  });
}
