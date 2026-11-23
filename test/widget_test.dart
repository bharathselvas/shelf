// Shelf smoke test: the composed app builds without error.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/main.dart';

import 'test_state.dart';

void main() {
  testWidgets('ShelfApp smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(ShelfApp(state: testMocks()));

    // Verify that app builds without error.
    expect(find.byType(ShelfApp), findsOneWidget);
  });

  testWidgets('the bottom glass indicator moves between destinations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(354, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(ShelfApp(state: testMocks()));
    await tester.pumpAndSettle();

    final indicator = find.byWidgetPredicate(
      (widget) =>
          widget is AnimatedPositioned &&
          widget.duration == const Duration(milliseconds: 240),
    );
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    final initialLeft = tester.widget<AnimatedPositioned>(indicator).left!;

    final profileTab = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.button == true &&
          widget.properties.label == 'Profile',
    );
    await tester.tap(profileTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(
      tester.widget<AnimatedPositioned>(indicator).left,
      greaterThan(initialLeft),
    );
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

    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
