import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';
import 'package:shelf/app/state/shelf_state.dart';

import 'test_state.dart';

/// Pumps the Figma-recreated analytics screen inside a fresh [ShelfState].
Widget _wrap(ShelfState state) => ShelfScope(
  state: state,
  child: const MaterialApp(home: Scaffold(body: AnalyticsScreen())),
);

void main() {
  group('AnalyticsScreen (Figma recreation)', () {
    testWidgets('renders header, selector and all cards', (tester) async {
      await tester.pumpWidget(_wrap(testMocks()));
      await tester.pumpAndSettle();

      expect(find.text('Analytics'), findsOneWidget);
      for (final tab in ['Week', 'Month', 'Year', 'All-Time']) {
        expect(find.text(tab), findsOneWidget);
      }
      for (final overline in [
        'READING PACE',
        'READING ACTIVITY',
        'BOOKS PER MONTH',
        'AVG / MONTH',
        'AVG / ACTIVE DAY',
        'TOP GENRES',
        'BOOK LENGTHS',
        'PERSONAL RECORDS',
      ]) {
        expect(find.text(overline), findsOneWidget);
      }
      // Month is the default period, matching the design.
      expect(find.text('32 pages/day avg'), findsOneWidget);
    });

    testWidgets('switching period updates the pace card', (tester) async {
      await tester.pumpWidget(_wrap(testMocks()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();

      expect(find.text('29 pages/day avg'), findsOneWidget);
      expect(find.text('32 pages/day avg'), findsNothing);
    });

    testWidgets('empty shelf falls back to sample content', (tester) async {
      await tester.pumpWidget(_wrap(testMocks()));
      await tester.pumpAndSettle();

      // Figma sample values, not crashes on empty data.
      expect(find.text('1,247'), findsOneWidget);
      expect(find.text('Longest book'), findsOneWidget);
      expect(find.text('847 pages'), findsOneWidget);
    });
  });
}
