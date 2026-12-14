@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/features/book/presentation/screens/book_detail_screen.dart';
import 'package:shelf/features/goals/presentation/screens/goals_screen.dart';
import 'package:shelf/features/quotes/presentation/screens/quotes_screen.dart';
import 'package:shelf/features/session/presentation/screens/reading_history_screen.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';
import 'package:shelf/main.dart';

import 'golden_harness.dart';

/// Golden images of every main screen, in light and dark, as an iPhone 15
/// (393 × 852 pt) and at 200% text on a small phone.
///
/// Goldens depend on the host's font rasteriser, so they are tagged and skipped
/// by default; run and refresh them on one machine:
///
///   flutter test --run-skipped --tags golden --update-goldens
void main() {
  setUpAll(loadShelfFonts);

  Finder tab(String label) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.button == true &&
        w.properties.label == label,
  );

  Future<void> show(
    WidgetTester tester,
    ShelfState state, {
    String? tabLabel,
    Widget Function(ShelfState state)? push,
  }) async {
    await tester.pumpWidget(ShelfApp(state: state));
    await tester.pumpAndSettle();
    if (tabLabel != null) {
      await tester.tap(tab(tabLabel));
      await tester.pumpAndSettle();
    }
    if (push != null) {
      final context = tester.element(find.byType(Scaffold).last);
      unawaited(
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => push(state))),
      );
      await tester.pumpAndSettle();
    }
  }

  final screens = <(String, String?, Widget Function(ShelfState)?)>[
    ('home', null, null),
    ('shelf', 'Shelf', null),
    ('analytics', 'Analytics', null),
    ('profile', 'Profile', null),
    ('book_detail', 'Shelf', (s) => BookDetailScreen(book: s.allBooks.first)),
    ('quotes', 'Profile', (s) => const QuotesScreen(shuffleSeed: 7)),
    ('history', 'Profile', (s) => const ReadingHistoryScreen()),
    ('goals', 'Profile', (s) => const GoalsScreen()),
    ('settings', 'Profile', (s) => const SettingsScreen()),
  ];

  for (final dark in [false, true]) {
    for (final (name, tabLabel, push) in screens) {
      final mode = dark ? 'dark' : 'light';
      testWidgets('$name ($mode)', (tester) async {
        tester.view.physicalSize = const Size(393 * 2, 852 * 2);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final state = await goldenLibrary();
        state.appearance = dark ? AppAppearance.dark : AppAppearance.light;
        await show(tester, state, tabLabel: tabLabel, push: push);
        await expectLater(
          find.byType(ShelfApp),
          matchesGoldenFile('screens/${name}_$mode.png'),
        );
      });
    }
  }

  for (final (name, tabLabel, push) in screens) {
    testWidgets('$name (200% text, 320pt)', (tester) async {
      tester.view.physicalSize = const Size(320 * 2, 640 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final state = await goldenLibrary();
      await show(tester, state, tabLabel: tabLabel, push: push);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(ShelfApp),
        matchesGoldenFile('screens/${name}_large_text.png'),
      );
    });
  }
}
