// Shelf smoke test: the composed app builds without error.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/app/shell/shelf_tab_bar.dart';
import 'package:shelf/features/profile/presentation/screens/profile_screen.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';
import 'package:shelf/main.dart';

import 'test_state.dart';

void main() {
  testWidgets('ShelfApp smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(ShelfApp(state: testMocks()));

    // Verify that app builds without error.
    expect(find.byType(ShelfApp), findsOneWidget);
  });

  Finder tab(String label) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        widget.properties.label == label,
  );

  bool isSelected(WidgetTester tester, String label) =>
      tester.widget<Semantics>(tab(label)).properties.selected == true;

  testWidgets('tabs switch destination and report selection', (tester) async {
    await tester.pumpWidget(ShelfApp(state: testMocks()));
    await tester.pumpAndSettle();

    expect(isSelected(tester, 'Home'), isTrue);
    await tester.tap(tab('Profile'));
    await tester.pumpAndSettle();

    expect(isSelected(tester, 'Profile'), isTrue);
    expect(isSelected(tester, 'Home'), isFalse);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a pushed screen keeps the tab bar; back and re-tap pop within the tab',
    (tester) async {
      await tester.pumpWidget(ShelfApp(state: testMocks()));
      await tester.pumpAndSettle();

      await tester.tap(tab('Shelf'));
      await tester.pumpAndSettle();
      final shelfContext = tester.element(find.byType(ShelfScreen));
      unawaited(
        Navigator.of(shelfContext).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Pushed detail')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pushed detail'), findsOneWidget);
      expect(find.byType(ShelfTabBar), findsOneWidget);

      // System back pops the tab's own stack, not the app.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Pushed detail'), findsNothing);
      expect(isSelected(tester, 'Shelf'), isTrue);

      // Tapping the selected tab returns its stack to the root.
      unawaited(
        Navigator.of(shelfContext).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Pushed again')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(tab('Shelf'));
      await tester.pumpAndSettle();
      expect(find.text('Pushed again'), findsNothing);

      // Back from another tab's root returns Home before leaving the app.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(isSelected(tester, 'Home'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the tab bar fits a narrow phone at 200% text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(ShelfApp(state: testMocks()));
    await tester.pumpAndSettle();
    for (final label in ['Home', 'Shelf', 'Analytics', 'Profile']) {
      expect(tab(label), findsOneWidget);
    }
    await tester.tap(tab('Analytics'));
    await tester.pumpAndSettle();
    expect(isSelected(tester, 'Analytics'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('high-contrast mode keeps the navigation surfaces opaque', (
    tester,
  ) async {
    await tester.pumpWidget(
      ShelfScope(
        state: testMocks(),
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(highContrast: true),
            child: const ShelfRootScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(ShelfTabBar),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
