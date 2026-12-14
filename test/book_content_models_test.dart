import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/reading_goal.dart';

void main() {
  final created = DateTime.utc(2026, 10, 8, 12);

  group('ReadingGoal', () {
    test('accepts the three supported shapes', () {
      final booksPerYear = ReadingGoal(
        id: 'g1',
        type: ReadingGoalType.booksPerYear,
        target: 50,
        year: 2026,
      );
      final booksPerMonth = ReadingGoal(
        id: 'g2',
        type: ReadingGoalType.booksPerMonth,
        target: 4,
        year: 2026,
        month: 10,
      );
      final pagesPerMonth = ReadingGoal(
        id: 'g3',
        type: ReadingGoalType.pagesPerMonth,
        target: 1000,
        year: 2026,
        month: 10,
      );

      expect(booksPerYear.month, isNull);
      expect(booksPerMonth.periodStart, DateTime(2026, 10));
      expect(booksPerMonth.periodEnd, DateTime(2026, 11));
      expect(pagesPerMonth.type.countsBooks, isFalse);
    });

    test('rejects a target below one', () {
      expect(
        () => ReadingGoal(
          id: 'g',
          type: ReadingGoalType.booksPerYear,
          target: 0,
          year: 2026,
        ),
        throwsArgumentError,
      );
      expect(
        () => ReadingGoal(
          id: 'g',
          type: ReadingGoalType.booksPerYear,
          target: -5,
          year: 2026,
        ),
        throwsArgumentError,
      );
    });

    test('rejects an empty id', () {
      expect(
        () => ReadingGoal(
          id: '   ',
          type: ReadingGoalType.booksPerYear,
          target: 5,
          year: 2026,
        ),
        throwsArgumentError,
      );
    });

    test(
      'a monthly goal needs a month and a yearly goal must not have one',
      () {
        expect(
          () => ReadingGoal(
            id: 'g',
            type: ReadingGoalType.booksPerMonth,
            target: 4,
            year: 2026,
          ),
          throwsArgumentError,
        );
        expect(
          () => ReadingGoal(
            id: 'g',
            type: ReadingGoalType.pagesPerMonth,
            target: 100,
            year: 2026,
            month: 13,
          ),
          throwsArgumentError,
        );
        expect(
          () => ReadingGoal(
            id: 'g',
            type: ReadingGoalType.booksPerYear,
            target: 12,
            year: 2026,
            month: 3,
          ),
          throwsArgumentError,
        );
      },
    );

    test('rejects an implausible year', () {
      expect(
        () => ReadingGoal(
          id: 'g',
          type: ReadingGoalType.booksPerYear,
          target: 12,
          year: 1200,
        ),
        throwsArgumentError,
      );
    });

    test('period boundaries are correct at year and month edges', () {
      final december = ReadingGoal(
        id: 'g',
        type: ReadingGoalType.booksPerMonth,
        target: 2,
        year: 2026,
        month: 12,
      );
      expect(december.periodEnd, DateTime(2027, 1));
      expect(december.covers(DateTime(2026, 12, 31, 23)), isTrue);
      expect(december.covers(DateTime(2027, 1, 1)), isFalse);

      final year = ReadingGoal(
        id: 'g',
        type: ReadingGoalType.booksPerYear,
        target: 24,
        year: 2026,
      );
      expect(year.periodEnd, DateTime(2027));
      expect(year.covers(DateTime(2026, 1, 1)), isTrue);
      expect(year.covers(DateTime(2025, 12, 31)), isFalse);
    });

    test('the slot key identifies one goal per type and period', () {
      ReadingGoal build(ReadingGoalType type, String id) => ReadingGoal(
        id: id,
        type: type,
        target: 10,
        year: 2026,
        month: type.isMonthly ? 10 : null,
      );
      // Same type and period, different ids: the same slot.
      expect(
        build(ReadingGoalType.booksPerMonth, 'a').slotKey,
        build(ReadingGoalType.booksPerMonth, 'b').slotKey,
      );
      // Different type or period: different slots.
      expect(
        build(ReadingGoalType.booksPerMonth, 'a').slotKey,
        isNot(build(ReadingGoalType.pagesPerMonth, 'a').slotKey),
      );
    });

    test('storage keys round trip and reject unknown values', () {
      for (final type in ReadingGoalType.values) {
        expect(ReadingGoalType.fromStorageKey(type.storageKey), type);
      }
      expect(ReadingGoalType.fromStorageKey('dailyPages'), isNull);
    });
  });

  group('GoalProgress', () {
    final goal = ReadingGoal(
      id: 'g',
      type: ReadingGoalType.booksPerYear,
      target: 50,
      year: 2026,
    );

    test('reports honest progress and clamps the fraction', () {
      expect(GoalProgress(goal: goal, current: 0).fraction, 0);
      expect(GoalProgress(goal: goal, current: 25).fraction, 0.5);
      expect(GoalProgress(goal: goal, current: 25).percent, 50);
      expect(GoalProgress(goal: goal, current: 25).label, '25 / 50');
      expect(GoalProgress(goal: goal, current: 25).remaining, 25);
      expect(GoalProgress(goal: goal, current: 25).achieved, isFalse);

      // Beyond the target is complete, not a >100% bar.
      final over = GoalProgress(goal: goal, current: 62);
      expect(over.fraction, 1.0);
      expect(over.percent, 100);
      expect(over.achieved, isTrue);
      expect(over.remaining, -12);
    });

    test('names the unit the goal counts in', () {
      expect(GoalProgress(goal: goal, current: 0).unit, 'books');
      final pages = ReadingGoal(
        id: 'g',
        type: ReadingGoalType.pagesPerMonth,
        target: 1000,
        year: 2026,
        month: 10,
      );
      expect(GoalProgress(goal: pages, current: 0).unit, 'pages');
    });
  });

  group('Note', () {
    test('accepts a book-level note with no page', () {
      final note = Note(
        id: 'n1',
        bookId: 'b1',
        text: 'The opening reframes the whole book.',
        createdAt: created,
      );
      expect(note.page, isNull);
      expect(note.isPinnedToPage, isFalse);
      expect(note.updatedAt, created);
    });

    test('trims the text and rejects a blank note', () {
      final note = Note(
        id: 'n1',
        bookId: 'b1',
        text: '  spaced  ',
        createdAt: created,
      );
      expect(note.text, 'spaced');

      expect(
        () => Note(id: 'n1', bookId: 'b1', text: '   ', createdAt: created),
        throwsArgumentError,
      );
    });

    test('rejects a negative page', () {
      expect(
        () => Note(
          id: 'n1',
          bookId: 'b1',
          text: 'x',
          page: -1,
          createdAt: created,
        ),
        throwsArgumentError,
      );
    });

    test('rejects empty ids', () {
      expect(
        () => Note(id: '', bookId: 'b1', text: 'x', createdAt: created),
        throwsArgumentError,
      );
      expect(
        () => Note(id: 'n', bookId: ' ', text: 'x', createdAt: created),
        throwsArgumentError,
      );
    });

    test('copyWith can clear the page', () {
      final note = Note(
        id: 'n1',
        bookId: 'b1',
        text: 'x',
        page: 12,
        createdAt: created,
      );
      expect(note.copyWith(clearPage: true).page, isNull);
      expect(note.copyWith(page: 20).page, 20);
    });
  });

  group('Bookmark', () {
    test('accepts page zero and rejects a negative page', () {
      expect(
        Bookmark(id: 'b', bookId: 'k', page: 0, createdAt: created).page,
        0,
      );
      expect(
        () => Bookmark(id: 'b', bookId: 'k', page: -1, createdAt: created),
        throwsArgumentError,
      );
    });

    test('normalises a blank label to null', () {
      expect(
        Bookmark(
          id: 'b',
          bookId: 'k',
          page: 1,
          label: '   ',
          createdAt: created,
        ).label,
        isNull,
      );
      expect(
        Bookmark(
          id: 'b',
          bookId: 'k',
          page: 1,
          label: ' key ',
          createdAt: created,
        ).label,
        'key',
      );
    });

    test('the slot key is one per book page', () {
      final a = Bookmark(id: 'x', bookId: 'b1', page: 41, createdAt: created);
      final b = Bookmark(id: 'y', bookId: 'b1', page: 41, createdAt: created);
      final c = Bookmark(id: 'z', bookId: 'b2', page: 41, createdAt: created);
      expect(a.slotKey, b.slotKey);
      expect(a.slotKey, isNot(c.slotKey));
    });
  });

  group('Quote', () {
    test('rejects an empty quote', () {
      expect(
        () => Quote(id: 'q', bookId: 'b', text: '', createdAt: created),
        throwsArgumentError,
      );
      expect(
        () => Quote(id: 'q', bookId: 'b', text: '  \n ', createdAt: created),
        throwsArgumentError,
      );
    });

    test('rejects a negative page but allows none', () {
      expect(
        () => Quote(
          id: 'q',
          bookId: 'b',
          text: 'x',
          page: -1,
          createdAt: created,
        ),
        throwsArgumentError,
      );
      expect(
        Quote(id: 'q', bookId: 'b', text: 'x', createdAt: created).page,
        isNull,
      );
    });

    test('trims the quoted text', () {
      expect(
        Quote(id: 'q', bookId: 'b', text: '  hi  ', createdAt: created).text,
        'hi',
      );
    });
  });

  group('Review', () {
    test('accepts 1 to 5 stars', () {
      for (var rating = 1; rating <= 5; rating++) {
        expect(
          Review(bookId: 'b', rating: rating, createdAt: created).rating,
          rating,
        );
      }
      expect(
        () => Review(bookId: 'b', rating: 0, createdAt: created),
        throwsArgumentError,
      );
      expect(
        () => Review(bookId: 'b', rating: 6, createdAt: created),
        throwsArgumentError,
      );
    });

    test('an empty review text means no review, which is valid', () {
      final bare = Review(bookId: 'b', rating: 4, createdAt: created);
      expect(bare.review, isNull);
      expect(bare.hasText, isFalse);

      final written = Review(
        bookId: 'b',
        rating: 4,
        review: '  good  ',
        createdAt: created,
      );
      expect(written.review, 'good');
      expect(written.hasText, isTrue);
    });

    test('rejects an empty book id', () {
      expect(
        () => Review(bookId: '', rating: 3, createdAt: created),
        throwsArgumentError,
      );
    });
  });
}
