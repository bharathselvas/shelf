import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

/// Month navigation for the activity heatmap.
///
/// The rules: the left arrow goes back a month, the right arrow goes forward a
/// month, the current month is the newest selectable month, and the forward
/// control is disabled once the reader is there.
void main() {
  /// "Today" is fixed at 8 October 2026 so every expectation is deterministic.
  final now = DateTime.utc(2026, 10, 8, 21);

  Future<ShelfState> build({
    Map<DateTime, int> sessionsByDay = const {},
  }) async {
    final sessions = MockReadingSessionRepository();
    final state = ShelfState(
      shelfRepository: MockShelfRepository(
        seed: [
          ShelfBook(
            book: Book(
              id: 'b1',
              title: 'Book b1',
              author: 'Author b1',
              coverUrl: 'https://example.com/b1.jpg',
              genres: const ['Fiction'],
              totalPages: 320,
            ),
          ),
        ],
      ),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: sessions,
      nowFn: () => now,
    );
    await state.init();

    var n = 0;
    for (final entry in sessionsByDay.entries) {
      await sessions.addSession(
        ReadingSession(
          id: 's${n++}',
          bookId: 'b1',
          startedAt: entry.key.toUtc(),
          endedAt: entry.key.add(const Duration(hours: 1)).toUtc(),
          startPage: 0,
          endPage: entry.value,
        ),
      );
    }
    return state;
  }

  Widget wrap(ShelfState state) => ShelfScope(
    state: state,
    child: const MaterialApp(home: Scaffold(body: AnalyticsScreen())),
  );

  Future<void> tapArrow(WidgetTester tester, String tooltip) async {
    final finder = find.byTooltip(tooltip);
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool arrowDisabled(WidgetTester tester, String tooltip) {
    // `find.byTooltip` finds the Tooltip that IconButton builds; the button
    // itself is its ancestor.
    final button = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip(tooltip),
        matching: find.byType(IconButton),
      ),
    );
    return button.onPressed == null;
  }

  group('the forward control', () {
    testWidgets('is disabled on the current month', (tester) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byTooltip('Next month'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(
        arrowDisabled(tester, 'Next month'),
        isTrue,
        reason:
            'there is no reading recorded in the future, so the current '
            'month is the newest one the reader can reach',
      );
    });

    testWidgets('is enabled once the reader has paged back', (tester) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      await tapArrow(tester, 'Previous month');

      expect(
        arrowDisabled(tester, 'Next month'),
        isFalse,
        reason: 'a past month can be moved forward from',
      );
    });

    testWidgets('is disabled again on returning to the current month', (
      tester,
    ) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      await tapArrow(tester, 'Previous month');
      expect(arrowDisabled(tester, 'Next month'), isFalse);

      await tapArrow(tester, 'Next month');
      expect(arrowDisabled(tester, 'Next month'), isTrue);
    });
  });

  group('moving between months', () {
    testWidgets('the left arrow selects the preceding month', (tester) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      expect(find.text('October 2026'), findsOneWidget);
      await tapArrow(tester, 'Previous month');
      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('October 2026'), findsNothing);
    });

    testWidgets('the right arrow selects the following month', (tester) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      await tapArrow(tester, 'Previous month');
      await tapArrow(tester, 'Next month');
      expect(find.text('October 2026'), findsOneWidget);
    });

    testWidgets('January goes back to December of the previous year', (
      tester,
    ) async {
      // "Today" is 8 October 2026, so nine steps back lands on January 2026
      // and one more on December 2025.
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      for (var i = 0; i < 9; i++) {
        await tapArrow(tester, 'Previous month');
      }
      expect(find.text('January 2026'), findsOneWidget);

      await tapArrow(tester, 'Previous month');
      expect(find.text('December 2025'), findsOneWidget);
    });

    testWidgets('December goes forward to January of the next year', (
      tester,
    ) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      // Two steps back from October 2026 is August 2026; ten steps back is
      // December 2025.
      for (var i = 0; i < 10; i++) {
        await tapArrow(tester, 'Previous month');
      }
      expect(find.text('December 2025'), findsOneWidget);

      await tapArrow(tester, 'Next month');
      expect(find.text('January 2026'), findsOneWidget);
    });
  });

  group('what moving months does', () {
    testWidgets('updates the activity shown for the month', (tester) async {
      final state = await build(
        sessionsByDay: {
          DateTime(2026, 9, 3, 10): 30,
          DateTime(2026, 10, 4, 10): 45,
        },
      );
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      // October has a session; September has one too.
      expect(find.textContaining('1 active day'), findsWidgets);

      await tapArrow(tester, 'Previous month');
      expect(find.text('September 2026'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('heatmap-day-2026-09-03')),
        findsOneWidget,
        reason: 'September has its own real session',
      );
      expect(
        find.byKey(const ValueKey('heatmap-day-2026-10-04')),
        findsNothing,
        reason: "October's cell is not drawn while September is shown",
      );
    });

    testWidgets('shows a month with no reading honestly', (tester) async {
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 45});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      await tapArrow(tester, 'Previous month');
      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('No reading recorded in this month'), findsOneWidget);
    });

    testWidgets('clears the selected day', (tester) async {
      final state = await build(
        sessionsByDay: {
          DateTime(2026, 9, 3, 10): 30,
          DateTime(2026, 10, 4, 10): 45,
        },
      );
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      final cell = find.byKey(const ValueKey('heatmap-day-2026-10-04'));
      await tester.scrollUntilVisible(
        cell,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(cell);
      await tester.pumpAndSettle();
      // The detail panel's empty prompt is unambiguous; the session count
      // appears in more than one card.
      expect(find.text('Tap a day to see what you read.'), findsNothing);

      await tapArrow(tester, 'Previous month');
      expect(
        find.text('Tap a day to see what you read.'),
        findsOneWidget,
        reason: "the previous month's day must not stay selected",
      );
    });

    testWidgets('leaves the analytics period alone', (tester) async {
      // Paging the heatmap is a separate navigation surface from the period
      // selector, and must not disturb it.
      final state = await build(
        sessionsByDay: {
          DateTime(2026, 9, 3, 10): 30,
          DateTime(2026, 10, 4, 10): 45,
        },
      );
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      expect(find.text('This Month'), findsOneWidget);

      await tapArrow(tester, 'Previous month');
      expect(
        find.text('This Month'),
        findsOneWidget,
        reason: 'the period selection is unaffected by month navigation',
      );
    });
  });

  group('a session change', () {
    testWidgets('refreshes the heatmap for the month', (tester) async {
      // A session last month, so the heatmap exists and October is empty.
      final state = await build(sessionsByDay: {DateTime(2026, 9, 3, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      expect(find.text('No reading recorded in this month'), findsOneWidget);

      // Record a session for today, as the app's own flow would.
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 8, 19),
        endTime: DateTime(2026, 10, 8, 20),
        startPage: 0,
        endPage: 30,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No reading recorded in this month'),
        findsNothing,
        reason: 'the month now has a session, so it is not empty any more',
      );
      expect(
        find.textContaining('1 active day'),
        findsWidgets,
        reason: 'the heatmap must show a session that was just recorded',
      );
    });
  });

  group('the reader keeps their place', () {
    testWidgets('paging a month does not throw the reader to the top of the '
        'page', (tester) async {
      // Changing the month reloads the screen. Without the scroll position
      // being restored, the page jumped back to the top, so every month
      // change cost a scroll down to the heatmap again.
      final state = await build(sessionsByDay: {DateTime(2026, 10, 4, 10): 30});
      await tester.pumpWidget(wrap(state));
      await tester.pumpAndSettle();

      // Scroll down until the heatmap's own control is on screen, and anchor
      // the measurement on that control: it lives inside the activity card, so
      // it moves with the card.
      final arrow = find.byTooltip('Previous month');
      await tester.ensureVisible(arrow);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(arrow).dy;

      await tester.tap(arrow);
      await tester.pumpAndSettle();

      final after = tester.getTopLeft(find.byTooltip('Previous month')).dy;
      expect(
        after,
        closeTo(before, 8),
        reason: 'the heatmap must stay where the reader left it',
      );
    });
  });
}
