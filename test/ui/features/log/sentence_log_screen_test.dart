import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:opengps_nmea/data/providers/transmission_provider.dart';
import 'package:opengps_nmea/ui/features/log/sentence_log_screen.dart';

void main() {
  group('SentenceLogScreen', () {
    testWidgets('shows empty state when no sentences have been logged', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SentenceLogScreen())),
      );

      expect(find.text('Sentence Log'), findsOneWidget);
      expect(find.textContaining('Nothing has been sent yet'), findsOneWidget);
      expect(find.byTooltip('Clear'), findsNothing);
    });

    testWidgets('displays logged NMEA and TAIP sentences and clears them', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(sentenceLogProvider.notifier).addAll([
        r'$GPGGA,115922.000,4825.9572,N,01700.2700,E,1,8,0.9,159.4,M,46.9,M,0,2*60',
        '>RPV43162+4843262+0170045001508412;ID=D001;*06<',
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SentenceLogScreen()),
        ),
      );
      await tester.pump();

      expect(find.textContaining(r'$GPGGA,'), findsOneWidget);
      expect(find.textContaining('>RPV43162'), findsOneWidget);
      expect(find.byTooltip('Copy all'), findsOneWidget);
      expect(find.byTooltip('Clear'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear'));
      await tester.pump();

      expect(find.textContaining('Nothing has been sent yet'), findsOneWidget);
      expect(container.read(sentenceLogProvider), isEmpty);
    });
  });
}
