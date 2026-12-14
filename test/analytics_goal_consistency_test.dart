import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_goal.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/domain/services/analytics_selector.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

ShelfBook _entry(String id, ReadingStatus status) => ShelfBook(
  book: Book(
    id: id,
    title: 'Book $id',
    author: 'Author $id',
    coverUrl: '',
    genres: const ['Fiction'],
    totalPages: 200,
  ),
  status: status,
  currentPage: status == ReadingStatus.finished ? 200 : 0,
);

/// Two finished books: one read this month (October), one only in March.
Future<ShelfState> _library() async {
  final sessions = MockReadingSessionRepository();
  final state = ShelfState(
    shelfRepository: MockShelfRepository(
      seed: [
        _entry('oct', ReadingStatus.finished),
        _entry('mar', ReadingStatus.finished),
      ],
    ),
    bookRepository: MockBookRepository(),
    profile: MockProfileRepository.profile,
    sessionRepository: sessions,
    goalRepository: MockReadingGoalRepository(),
    noteRepository: MockBookNoteRepository(),
    bookmarkRepository: MockBookmarkRepository(),
    quoteRepository: MockBookQuoteRepository(),
    reviewRepository: MockBookReviewRepository(),
    nowFn: () => DateTime(2026, 10, 20, 12).toUtc(),
  );
  await state.init();
  for (final (id, month) in [('oct', 10), ('mar', 3)]) {
    await sessions.addSession(
      ReadingSession(
        id: 's-$id',
        bookId: id,
        startedAt: DateTime(2026, month, 5, 20).toUtc(),
        endedAt: DateTime(2026, month, 5, 21).toUtc(),
        startPage: 0,
        endPage: 200,
      ),
    );
  }
  return state;
}

Future<void> _pump(WidgetTester tester, ShelfState state) async {
  tester.view.physicalSize = const Size(430, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ShelfScope(
      state: state,
      child: const MaterialApp(home: Scaffold(body: AnalyticsScreen())),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the month recap counts only books read this month', (
    tester,
  ) async {
    await _pump(tester, await _library());
    // One book (October's), not every finished book.
    final tile = find.ancestor(
      of: find.text('BOOKS FINISHED'),
      matching: find.byType(Column),
    );
    expect(
      find.descendant(of: tile.first, matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets('the shared recap image agrees with the screen', (tester) async {
    final state = await _library();
    final snapshot = AnalyticsSelector.compute(
      sessions: await state.allSessions(),
      library: state.allBooks,
      period: AnalyticsPeriodView.month,
      now: state.nowLocal,
      offset: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ShareRecapCard(snapshot: snapshot, library: state.allBooks),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Shelf · October 2026'), findsOneWidget);
    final finished = find.ancestor(
      of: find.text('finished'),
      matching: find.byType(Column),
    );
    expect(
      find.descendant(of: finished.first, matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets('the yearly card counts the whole year, with no invented '
      'target when the reader has no goal', (tester) async {
    await _pump(tester, await _library());
    // Both books were finished in 2026, even though the month view only
    // shows October.
    expect(find.text('2 books finished in 2026'), findsOneWidget);
    expect(find.textContaining('/ 12 books'), findsNothing);
    expect(find.text('Set a yearly goal'), findsOneWidget);
  });

  testWidgets('the yearly card measures against the reader\'s own goal', (
    tester,
  ) async {
    final state = await _library();
    expect(
      await state.saveGoal(
        type: ReadingGoalType.booksPerYear,
        target: 24,
        year: 2026,
      ),
      isTrue,
    );
    await _pump(tester, state);
    expect(find.text('2 / 24 books in 2026'), findsOneWidget);
    expect(find.text('Set a yearly goal'), findsNothing);
  });

  testWidgets('"All" reports this year, not 1970', (tester) async {
    await _pump(tester, await _library());
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1970'), findsNothing);
    expect(find.text('2 books finished in 2026'), findsOneWidget);
  });
}
