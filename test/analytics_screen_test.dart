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

    testWidgets('renders the heatmap and calendar', (tester) async {
      await buildWithSessions();
      await tester.pumpWidget(_wrap(state));
      await tester.pumpAndSettle();

      expect(find.text('READING ACTIVITY'), findsOneWidget);
      expect(find.text('CALENDAR'), findsOneWidget);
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

      final dayCell = find.byKey(const ValueKey('calendar-day-2026-10-08'));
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
}