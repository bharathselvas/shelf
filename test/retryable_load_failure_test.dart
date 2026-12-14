import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';
import 'package:shelf/features/home/presentation/screens/home_screen.dart';
import 'package:shelf/features/shared/presentation/widgets/load_failure.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';

import 'helpers/mock/mock_reading_session_repository.dart';
import 'test_state.dart';

Widget _app(Widget screen, MockReadingSessionRepository sessions) =>
    MaterialApp(
      home: ShelfScope(
        state: testMocks(sessions: sessions),
        child: screen,
      ),
    );

void main() {
  for (final screen in <({String name, Widget child})>[
    (name: 'Home', child: const HomeScreen()),
    (name: 'Analytics', child: const AnalyticsScreen()),
  ]) {
    testWidgets('${screen.name} gives a failed activity read a retry path', (
      tester,
    ) async {
      final sessions = MockReadingSessionRepository(
        allSessionsError: StateError('database unavailable'),
      );

      await tester.pumpWidget(_app(screen.child, sessions));
      await tester.pumpAndSettle();

      expect(find.byType(LoadFailure), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      sessions.allSessionsError = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.byType(LoadFailure), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Shelf says when a recency sort is built on a failed read', (
    tester,
  ) async {
    final sessions = MockReadingSessionRepository(
      allSessionsError: StateError('database unavailable'),
    );

    await tester.pumpWidget(_app(const ShelfScreen(), sessions));
    await tester.pumpAndSettle();

    // The default order does not depend on sessions, so nothing is claimed.
    expect(find.byType(LoadFailure), findsNothing);
    expect(tester.takeException(), isNull, reason: 'initial');

    await tester.tap(find.text('Sort'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'sort sheet');
    await tester.tap(find.text('Recently Read').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'after sort');

    expect(find.byType(LoadFailure), findsOneWidget);

    sessions.allSessionsError = null;
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.byType(LoadFailure), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
