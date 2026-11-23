import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/book_content.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_goal.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/services/reading_analytics_builder.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

class _Clock {
  _Clock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration by) => now = now.add(by);
}

Book _book(
  String id, {
  int? totalPages = 320,
  List<String> genres = const ['Fiction'],
}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: '',
  genres: genres,
  totalPages: totalPages,
);

ShelfBook _entry(
  String id, {
  ReadingStatus status = ReadingStatus.reading,
  int currentPage = 0,
}) => ShelfBook(book: _book(id), status: status, currentPage: currentPage);

void main() {
  late _Clock clock;
  late MockReadingSessionRepository sessions;
  late ShelfState state;

  /// 8 October 2026, so the fixtures' dates are anchored to a real "today".
  final today = DateTime(2026, 10, 8, 21);

  Future<void> build([List<ShelfBook>? library]) async {
    clock = _Clock(today.toUtc());
    sessions = MockReadingSessionRepository();
    state = ShelfState(
      shelfRepository: MockShelfRepository(seed: library ?? const []),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: sessions,
      goalRepository: MockReadingGoalRepository(),
      noteRepository: MockBookNoteRepository(),
      bookmarkRepository: MockBookmarkRepository(),
      quoteRepository: MockBookQuoteRepository(),
      reviewRepository: MockBookReviewRepository(),
      nowFn: clock.call,
    );
    await state.init();
  }

  Future<void> session(
    String bookId,
    DateTime start, {
    int minutes = 45,
    int pages = 20,
  }) => state.addSession(
    bookId: bookId,
    startTime: start,
    endTime: start.add(Duration(minutes: minutes)),
    startPage: 0,
    endPage: pages,
  );

  group('goals', () {
    test('progress is derived from finished books, not a counter', () async {
      await build([
        _entry('b1', status: ReadingStatus.finished),
        _entry('b2', status: ReadingStatus.finished),
        _entry('b3', status: ReadingStatus.reading),
      ]);
      // Reading activity so the finished books can be attributed to the year.
      await session('b1', DateTime(2026, 10, 1, 20));
      await session('b2', DateTime(2026, 10, 2, 20));

      expect(
        await state.saveGoal(
          type: ReadingGoalType.booksPerYear,
          target: 10,
          year: 2026,
        ),
        isTrue,
      );

      final progress = (await state.goalProgress()).single;
      expect(progress.target, 10);
      expect(progress.current, 2);
      expect(progress.label, '2 / 10');
      expect(progress.fraction, closeTo(0.2, 0.001));
      expect(progress.achieved, isFalse);
    });

    test('pages per month counts real session pages in that month', () async {
      await build([_entry('b1')]);
      await session('b1', DateTime(2026, 10, 3, 20), pages: 30);
      await session('b1', DateTime(2026, 10, 4, 20), pages: 70);
      // Outside the goal period.
      await session('b1', DateTime(2026, 9, 20, 20), pages: 500);

      await state.saveGoal(
        type: ReadingGoalType.pagesPerMonth,
        target: 100,
        year: 2026,
        month: 10,
      );

      final progress = (await state.goalProgress()).single;
      expect(progress.current, 100);
      expect(progress.achieved, isTrue);
      expect(progress.percent, 100);
    });

    test(
      'saving the same slot twice edits it rather than duplicating',
      () async {
        await build([_entry('b1')]);
        await state.saveGoal(
          type: ReadingGoalType.booksPerYear,
          target: 10,
          year: 2026,
        );
        await state.saveGoal(
          type: ReadingGoalType.booksPerYear,
          target: 20,
          year: 2026,
        );

        final goals = await state.goals();
        expect(goals, hasLength(1));
        expect(goals.single.target, 20);
      },
    );

    test('a target below one is refused', () async {
      await build([_entry('b1')]);
      expect(
        await state.saveGoal(type: ReadingGoalType.booksPerYear, target: 0),
        isFalse,
      );
      expect(state.lastValidationError, ShelfValidationError.invalidGoalTarget);
      expect(await state.goals(), isEmpty);
    });

    test('a monthly goal respects the month boundary', () async {
      await build([
        _entry('b1', status: ReadingStatus.finished),
        _entry('b2', status: ReadingStatus.finished),
      ]);
      await session('b1', DateTime(2026, 9, 10, 20));
      await session('b2', DateTime(2026, 10, 10, 20));

      await state.saveGoal(
        type: ReadingGoalType.booksPerMonth,
        target: 5,
        year: 2026,
        month: 10,
      );
      final october = (await state.goalProgress()).single;
      expect(october.current, 1);

      await state.saveGoal(
        type: ReadingGoalType.booksPerMonth,
        target: 5,
        year: 2026,
        month: 9,
      );
      final september = (await state.goalProgress()).firstWhere(
        (g) => g.goal.month == 9,
      );
      expect(september.current, 1);
    });

    test('a deleted goal is gone', () async {
      await build([_entry('b1')]);
      await state.saveGoal(
        type: ReadingGoalType.booksPerYear,
        target: 10,
        year: 2026,
      );
      final id = (await state.goals()).single.id;
      expect(await state.deleteGoal(id), isTrue);
      expect(await state.goals(), isEmpty);
      expect(await state.goalProgress(), isEmpty);
    });

    test('goals fail cleanly when the backend stores none', () async {
      final bare = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        nowFn: clock.call,
      );
      expect(bare.libraryContentSupported, isFalse);
      expect(
        await bare.saveGoal(type: ReadingGoalType.booksPerYear, target: 5),
        isFalse,
      );
      expect(bare.lastValidationError, ShelfValidationError.unsupported);
      expect(await bare.goals(), isEmpty);
      expect(await bare.goalProgress(), isEmpty);
    });
  });

  group('notes', () {
    test('add, list, edit and delete', () async {
      await build([_entry('b1')]);
      expect(
        await state.addNote(bookId: 'b1', text: 'A thought', page: 12),
        isTrue,
      );

      BookContent content = await state.bookContent('b1');
      expect(content.notes, hasLength(1));
      expect(content.notes.single.text, 'A thought');
      expect(content.notes.single.page, 12);
      expect(content.itemCount, 1);

      expect(
        await state.updateNote(id: content.notes.single.id, text: 'Edited'),
        isTrue,
      );
      content = await state.bookContent('b1');
      expect(content.notes.single.text, 'Edited');
      expect(content.notes.single.page, isNull, reason: 'page cleared');

      expect(await state.deleteNote(content.notes.single.id), isTrue);
      expect((await state.bookContent('b1')).notes, isEmpty);
    });

    test('blank text and negative pages are refused', () async {
      await build([_entry('b1')]);
      expect(await state.addNote(bookId: 'b1', text: '   '), isFalse);
      expect(state.lastValidationError, ShelfValidationError.emptyText);

      expect(await state.addNote(bookId: 'b1', text: 'x', page: -2), isFalse);
      expect(state.lastValidationError, ShelfValidationError.negativePage);
      expect((await state.bookContent('b1')).notes, isEmpty);
    });

    test('a note for a book that is not shelved is refused', () async {
      await build([_entry('b1')]);
      expect(await state.addNote(bookId: 'ghost', text: 'x'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.unknownBook);
    });
  });

  group('bookmarks', () {
    test('add, list and delete', () async {
      await build([_entry('b1')]);
      expect(await state.addBookmark(bookId: 'b1', page: 41), isTrue);
      expect(await state.addBookmark(bookId: 'b1', page: 90), isTrue);

      final content = await state.bookContent('b1');
      expect(content.bookmarks.map((b) => b.page), [41, 90]);

      expect(await state.deleteBookmark(content.bookmarks.first.id), isTrue);
      expect((await state.bookContent('b1')).bookmarks.map((b) => b.page), [
        90,
      ]);
    });

    test('the same page cannot be bookmarked twice', () async {
      await build([_entry('b1')]);
      expect(await state.addBookmark(bookId: 'b1', page: 41), isTrue);
      expect(await state.addBookmark(bookId: 'b1', page: 41), isFalse);
      expect(state.lastValidationError, ShelfValidationError.duplicateBookmark);
      expect((await state.bookContent('b1')).bookmarks, hasLength(1));
    });

    test('a negative page is refused', () async {
      await build([_entry('b1')]);
      expect(await state.addBookmark(bookId: 'b1', page: -1), isFalse);
      expect(state.lastValidationError, ShelfValidationError.negativePage);
    });
  });

  group('quotes', () {
    test('add, edit and delete', () async {
      await build([_entry('b1')]);
      expect(
        await state.addQuote(
          bookId: 'b1',
          text: 'A line worth keeping.',
          page: 7,
        ),
        isTrue,
      );
      final content = await state.bookContent('b1');
      expect(content.quotes.single.text, 'A line worth keeping.');

      expect(
        await state.updateQuote(id: content.quotes.single.id, text: 'Edited'),
        isTrue,
      );
      expect((await state.bookContent('b1')).quotes.single.text, 'Edited');

      expect(await state.deleteQuote(content.quotes.single.id), isTrue);
      expect((await state.bookContent('b1')).quotes, isEmpty);
    });

    test('a blank quote is refused', () async {
      await build([_entry('b1')]);
      expect(await state.addQuote(bookId: 'b1', text: '  '), isFalse);
      expect(state.lastValidationError, ShelfValidationError.emptyText);
    });
  });

  group('reviews', () {
    test('set, replace and remove, keeping the original date', () async {
      await build([_entry('b1')]);
      expect(await state.setReview(bookId: 'b1', rating: 3), isTrue);

      BookContent content = await state.bookContent('b1');
      expect(content.review!.rating, 3);
      expect(content.review!.review, isNull);
      final createdAt = content.review!.createdAt;

      clock.advance(const Duration(days: 5));
      expect(
        await state.setReview(bookId: 'b1', rating: 5, review: 'Loved it'),
        isTrue,
      );

      content = await state.bookContent('b1');
      expect(content.review!.rating, 5);
      expect(content.review!.review, 'Loved it');
      expect(
        content.review!.createdAt,
        createdAt,
        reason: 'the original rating date is preserved when editing',
      );
      expect(content.review!.updatedAt.isAfter(createdAt), isTrue);

      expect(await state.deleteReview('b1'), isTrue);
      expect((await state.bookContent('b1')).review, isNull);
      expect(await state.deleteReview('b1'), isFalse);
    });

    test('a rating outside 1..5 is refused', () async {
      await build([_entry('b1')]);
      expect(await state.setReview(bookId: 'b1', rating: 0), isFalse);
      expect(await state.setReview(bookId: 'b1', rating: 6), isFalse);
      expect((await state.bookContent('b1')).review, isNull);
    });
  });

  group('analytics and streaks', () {
    test('period switching genuinely changes the figures', () async {
      await build([_entry('b1')]);
      await session('b1', DateTime(2026, 10, 8, 20), pages: 25);
      await session('b1', DateTime(2026, 8, 1, 20), pages: 100);

      final today = await state.analytics(AnalyticsPeriod.today);
      expect(today.summary.pagesRead, 25);
      expect(today.summary.sessionCount, 1);

      final month = await state.analytics(AnalyticsPeriod.month);
      expect(month.summary.pagesRead, 25);

      final allTime = await state.analytics(AnalyticsPeriod.allTime);
      expect(allTime.summary.pagesRead, 125);
      expect(allTime.summary.sessionCount, 2);

      final year = await state.analytics(AnalyticsPeriod.year);
      // The August session is inside the 2026 calendar year, so This Year
      // counts it too — unlike This Month, which only takes October.
      expect(year.summary.pagesRead, 125);
    });

    test('an edited session moves the analytics immediately', () async {
      await build([_entry('b1')]);
      await session('b1', DateTime(2026, 10, 8, 20), pages: 25);
      final id = (await sessions.allSessions()).single.id;

      expect(
        (await state.analytics(AnalyticsPeriod.today)).summary.pagesRead,
        25,
      );

      await state.updateSession(
        id: id,
        startTime: DateTime(2026, 10, 8, 20),
        endTime: DateTime(2026, 10, 8, 21),
        startPage: 0,
        endPage: 90,
      );

      expect(
        (await state.analytics(AnalyticsPeriod.today)).summary.pagesRead,
        90,
      );
    });

    test('a streak is zero with no sessions', () async {
      await build([_entry('b1')]);
      expect((await state.streak()).current, 0);
      expect((await state.streak()).longest, 0);
    });

    test('consecutive sessions produce a streak ending today', () async {
      await build([_entry('b1')]);
      for (final day in [6, 7, 8]) {
        await session('b1', DateTime(2026, 10, day, 20));
      }
      final streak = await state.streak();
      expect(streak.current, 3);
      expect(streak.longest, 3);
      expect(streak.currentIncludesToday, isTrue);
    });

    test('insights stay silent below the evidence threshold', () async {
      await build([_entry('b1')]);
      // Two sessions: not enough to claim a pattern.
      await session('b1', DateTime(2026, 10, 8, 9));
      await session('b1', DateTime(2026, 10, 8, 21));
      final insights = await state.insights();

      expect(insights.where((i) => i.id == 'active_weekday'), isEmpty);
      expect(insights.where((i) => i.id == 'active_hour'), isEmpty);
      expect(
        insights.where((i) => i.id == 'avg_session'),
        isEmpty,
        reason: 'a typical session needs a real sample',
      );
    });

    test('insights appear once there is enough data', () async {
      await build([_entry('b1', status: ReadingStatus.finished), _entry('b2')]);
      // Ten sessions, every one on a Monday, walking back weekly from the
      // Monday before the mocked "today" (8 Oct 2026, a Thursday). Seeding
      // days after the clock would make all-time legitimately drop them.
      for (var i = 0; i < 10; i++) {
        await session(
          i.isEven ? 'b1' : 'b2',
          DateTime(2026, 10, 5 - 7 * i, 9 + (i % 3)),
          minutes: 30,
          pages: 15,
        );
      }

      final insights = await state.insights();
      final ids = insights.map((i) => i.id).toSet();
      // The last session is over a month before "today", so the consecutive-day
      // current streak is gone; the run is remembered as the longest.
      expect(ids, contains('longest_streak'));
      expect(ids, isNot(contains('current_streak')));
      expect(ids, contains('avg_session'));
      expect(ids, contains('active_weekday'));

      final weekday = insights.firstWhere((i) => i.id == 'active_weekday');
      expect(weekday.value, 'Monday');
      expect(weekday.sampleSize, 10);
    });

    test('no insights at all with no sessions', () async {
      await build([_entry('b1')]);
      expect(await state.insights(), isEmpty);
    });
  });

  group('per-book statistics', () {
    test('bookStats aggregates a book\'s own sessions', () async {
      await build([_entry('b1'), _entry('b2')]);
      await session('b1', DateTime(2026, 10, 7, 20), minutes: 60, pages: 30);
      await session('b1', DateTime(2026, 10, 8, 20), minutes: 30, pages: 15);
      await session('b2', DateTime(2026, 10, 8, 20), minutes: 90, pages: 90);

      final b1 = await state.bookStats('b1');
      expect(b1.sessionCount, 2);
      expect(b1.pagesRead, 45);
      expect(b1.totalTime, const Duration(minutes: 90));
      expect(b1.averagePagesPerSession, 22.5);
      expect(b1.lastReadAt, isNotNull);

      final b2 = await state.bookStats('b2');
      expect(b2.pagesRead, 90);
      expect(b1.pagesRead, 45);
    });

    test('bookStats is empty for a book with no sessions', () async {
      await build([_entry('b1')]);
      final stats = await state.bookStats('b1');
      expect(stats.isEmpty, isTrue);
      expect(stats.pagesRead, 0);
      expect(stats.averagePagesPerSession, 0);
      expect(stats.lastReadAt, isNull);
    });

    test(
      'a book with no sessions still reports its page count honestly',
      () async {
        await build([
          ShelfBook(
            book: _book('b1', totalPages: null),
            status: ReadingStatus.reading,
            currentPage: 42,
          ),
        ]);
        final entry = state.bookById('b1')!;
        expect(entry.totalPages, isNull);
        expect(entry.progressPercent, 0, reason: 'no invented page count');
        expect(entry.progressLabel, 'Page 42');
      },
    );
  });

  group('history is untouched by progress edits', () {
    test('changing a page does not create reading history', () async {
      await build([_entry('b1')]);
      await state.updatePage('b1', 200);
      expect(await state.allSessions(), isEmpty);
      expect((await state.streak()).current, 0);
      expect(
        (await state.analytics(AnalyticsPeriod.allTime)).sessions,
        isEmpty,
      );
    });

    test('adding a book does not create reading history', () async {
      await build();
      await state.addBook(_book('b1').copy());
      expect(await state.allSessions(), isEmpty);
      expect(
        (await state.analytics(AnalyticsPeriod.allTime)).sessions,
        isEmpty,
      );
    });
  });

  group('book acquisition and page counts', () {
    test(
      'acquisition details and page-count edits update the shelf record',
      () async {
        await build([_entry('b1', currentPage: 250)]);

        expect(
          await state.updateBookAcquisition(
            bookId: 'b1',
            source: 'From Mira',
            price: 12.99,
            currency: 'eur',
            acquiredDate: DateTime(2026, 10, 4, 17),
          ),
          isTrue,
        );
        final acquired = state.bookById('b1')!.book;
        expect(acquired.source, 'From Mira');
        expect(acquired.price, 12.99);
        expect(acquired.currency, 'EUR');
        expect(acquired.acquiredDate, DateTime(2026, 10, 4));

        expect(await state.updateTotalPages('b1', 180), isTrue);
        final updated = state.bookById('b1')!;
        expect(updated.totalPages, 180);
        expect(updated.currentPage, 180);
      },
    );

    test('invalid acquisition values and page counts are refused', () async {
      await build([_entry('b1')]);

      expect(
        await state.updateBookAcquisition(
          bookId: 'b1',
          source: 'Bought',
          price: -1,
          currency: 'USD',
          acquiredDate: null,
        ),
        isFalse,
      );
      expect(
        state.lastValidationError,
        ShelfValidationError.invalidAcquisitionDetails,
      );
      expect(await state.updateTotalPages('b1', 0), isFalse);
      expect(state.lastValidationError, ShelfValidationError.invalidBookLength);
    });
  });
}
