import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

Book _book(String id, {int? totalPages = 320, List<String> genres = const ['Fiction']}) =>
    Book(
      id: id,
      title: 'Book $id',
      author: 'Author $id',
      coverUrl: 'https://example.com/$id.jpg',
      genres: genres,
      totalPages: totalPages,
    );

ShelfBook _entry(String id, {ReadingStatus status = ReadingStatus.reading}) =>
    ShelfBook(book: _book(id), status: status);

Widget _wrap(ShelfState state) => ShelfScope(
  state: state,
  child: const MaterialApp(home: Scaffold(body: AnalyticsScreen())),
);

void main() {
  group('AnalyticsScreen with no reading data', () {
    testWidgets('says there is no reading rather than showing sample figures',
        (tester) async {
      await tester.pumpWidget(_wrap(testMocks()));
      await tester.pumpAndSettle();

      expect(find.text('Analytics'), findsOneWidget);
      // The honest empty state, not invented numbers.
      expect(find.textContaining('No reading recorded'), findsOneWidget);

      // None of the old sample values may reappear anywhere.
      for (final sample in [
        '1,247',
        '32 pages/day avg',
        '29 pages/day avg',
        '23 days',
        'March 2024',
        '847 pages',
        '▲ 12%',
      ]) {
        expect(find.text(sample), findsNothing, reason: sample);
      }
    });

    testWidgets('still offers every period selector', (tester) async {
      await tester.pumpWidget(_wrap(testMocks()));
      await tester.pumpAndSettle();

      for (final period in ['Today', 'This Week', 'This Month', 'This Year', 'All Time']) {
        expect(find.text(period), findsOneWidget, reason: period);
      }
    });
  });

  group('AnalyticsScreen with real sessions', () {
    late ShelfState state;
    late MockReadingSessionRepository sessions;

    Future<void> buildWithSessions() async {
      final now = DateTime(2026, 10, 8, 21);
      sessions = MockReadingSessionRepository();
      state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1'), _entry('b2')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: sessions,
        nowFn: () => now.toUtc(),
      );
      await state.init();
      await sessions.addSession(
        ReadingSession(
          id: 's1',
          bookId: 'b1',
          startedAt: DateTime(2026, 10, 8, 19).toUtc(),
          endedAt: DateTime(2026, 10, 8, 20).toUtc(),
          startPage: 10,
          endPage: 60,
        ),
      );
      await sessions.addSession(
        ReadingSession(
          id: 's2',
          bookId: 'b2',
          startedAt: DateTime(2026, 10, 8, 20).toUtc(),
          endedAt: DateTime(2026, 10, 8, 21).toUtc(),
          startPage: 0,
          endPage: 25,
        ),
      );
    }

    testWidgets('shows the real totals for the selected period', (tester) async {
      await buildWithSessions();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      // Today: 2 sessions, 75 pages, 120 minutes.
      expect(find.text('75'), findsWidgets); // pages read
      expect(find.text('2h'), findsWidgets); // reading time
      expect(find.text('2'), findsWidgets); // session count
      expect(find.textContaining('No reading recorded'), findsNothing);
    });

    testWidgets('switching period changes the numbers', (tester) async {
      await buildWithSessions();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      // Today has data.
      expect(find.text('2h'), findsWidgets);

      // Sessions from two months ago: "this month" must drop them, but
      // "all time" must not.
      await sessions.addSession(
        ReadingSession(
          id: 's3',
          bookId: 'b1',
          startedAt: DateTime(2026, 8, 1, 10).toUtc(),
          endedAt: DateTime(2026, 8, 1, 11).toUtc(),
          startPage: 0,
          endPage: 100,
        ),
      );

      await tester.tap(find.text('This Month'));
      await tester.pumpAndSettle();
      // August is outside October, so the 100-page session is excluded.
      expect(find.text('100'), findsNothing);

      await tester.tap(find.text('All Time'));
      await tester.pumpAndSettle();
      // All time includes it: 175 pages.
      expect(find.text('175'), findsWidgets);
    });

    testWidgets('renders the monthly activity heatmap', (tester) async {
      await buildWithSessions();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      expect(find.text('READING ACTIVITY'), findsOneWidget);
      // The month being shown is named, with the navigation beside it.
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.byTooltip('Previous month'), findsOneWidget);
      expect(find.byTooltip('Next month'), findsOneWidget);
      expect(
        tester.getSize(find.byTooltip('Previous month')),
        const Size(48, 48),
      );
      expect(
        tester.getSize(find.byTooltip('Next month')),
        const Size(48, 48),
      );
      expect(find.text('PER BOOK'), findsOneWidget);
      // Real per-book figures.
      expect(find.textContaining('50 pages'), findsOneWidget);
      expect(find.textContaining('25 pages'), findsOneWidget);
    });

    testWidgets('tapping a calendar day shows that day\'s sessions', (
      tester,
    ) async {
      await buildWithSessions();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      final dayCell = find.byKey(const ValueKey('heatmap-day-2026-10-08'));
      await tester.scrollUntilVisible(
        dayCell,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(dayCell);
      await tester.pumpAndSettle();

      expect(find.textContaining('2 sessions'), findsWidgets);
      // Both books are named in the day detail.
      expect(find.textContaining('Book b1'), findsWidgets);
      expect(find.textContaining('Book b2'), findsWidgets);
    });

    testWidgets('shows real personal records', (tester) async {
      await buildWithSessions();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      expect(find.text('PERSONAL RECORDS'), findsOneWidget);
      expect(find.text('Busiest day'), findsOneWidget);
      // The busiest day really is 8 October, and it is labelled as such.
      expect(find.textContaining('Oct 8'), findsWidgets);
    });
  });

  group('AnalyticsScreen reacts to state changes', () {
    testWidgets('adding a session updates the totals', (tester) async {
      final now = DateTime(2026, 10, 8, 21);
      final sessions = MockReadingSessionRepository();
      final state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: sessions,
        nowFn: () => now.toUtc(),
      );
      await state.init();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();
      expect(find.textContaining('No reading recorded'), findsOneWidget);

      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 8, 19),
        endTime: DateTime(2026, 10, 8, 20),
        startPage: 0,
        endPage: 40,
      );
      await tester.pumpAndSettle();

      expect(find.text('40'), findsWidgets);
      expect(find.text('1h'), findsWidgets);
    });

    testWidgets('deleting the only session returns it to the empty state', (
      tester,
    ) async {
      final now = DateTime(2026, 10, 8, 21);
      final sessions = MockReadingSessionRepository();
      final state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: sessions,
        nowFn: () => now.toUtc(),
      );
      await state.init();
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 8, 19),
        endTime: DateTime(2026, 10, 8, 20),
        startPage: 0,
        endPage: 40,
      );
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();
      expect(find.textContaining('No reading recorded'), findsNothing);

      await state.deleteSession((await sessions.allSessions()).single.id);
      await tester.pumpAndSettle();

      expect(find.textContaining('No reading recorded'), findsOneWidget);
    });
  });

  group('Activity heatmap month navigation', () {
    late ShelfState state;
    late MockReadingSessionRepository sessions;

    /// Sessions spread over three months, with "today" fixed at 8 Oct 2026.
    Future<void> buildAcrossMonths() async {
      final now = DateTime(2026, 10, 8, 21);
      sessions = MockReadingSessionRepository();
      state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: sessions,
        nowFn: () => now.toUtc(),
      );
      await state.init();
      for (final entry in {
        'aug': DateTime(2026, 8, 12, 10),
        'sep': DateTime(2026, 9, 3, 10),
        'oct': DateTime(2026, 10, 4, 10),
      }.entries) {
        await sessions.addSession(
          ReadingSession(
            id: entry.key,
            bookId: 'b1',
            startedAt: entry.value.toUtc(),
            endedAt: entry.value.add(const Duration(hours: 1)).toUtc(),
            startPage: 0,
            endPage: 30,
          ),
        );
      }
    }

    String monthHeading() => 'September 2026';

    /// Steps the heatmap back one month, scrolling the control into view
    /// first: the header row moves as the month heading changes width.
    Future<void> stepBack(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byTooltip('Previous month'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
    }

    testWidgets('paging back shows that month\'s real reading, not an empty '
        'month', (tester) async {
      await buildAcrossMonths();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      // The heatmap opens on the current month.
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.textContaining('1 active day ·'), findsOneWidget);

      // One month back. "This Month" analytics is selected by default, so the
      // September session is outside the period — the heatmap must still read
      // September from storage rather than showing nothing.
      await stepBack(tester);

      expect(find.text(monthHeading()), findsOneWidget);
      expect(
        find.textContaining('1 active day ·'),
        findsOneWidget,
        reason: 'September has a real session on file',
      );
      expect(
        find.byKey(const ValueKey('heatmap-day-2026-09-03')),
        findsOneWidget,
      );
    });

    testWidgets('paging to a month with no reading says so honestly', (
      tester,
    ) async {
      await buildAcrossMonths();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      await stepBack(tester);
      await stepBack(tester);

      expect(find.text('August 2026'), findsOneWidget);
      expect(find.textContaining('1 active day ·'), findsOneWidget);

      // Another step back to July, which genuinely has nothing.
      await stepBack(tester);
      expect(find.text('July 2026'), findsOneWidget);
      expect(find.text('No reading recorded in this month'), findsOneWidget);
    });
  });
}
