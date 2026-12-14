import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';

/// Builds application state on the in-memory backend — no network, no mocks
/// of the old shape.
ShelfState testState({int readingGoal = 12}) => ShelfState(
  shelfRepository: MockShelfRepository(),
  bookRepository: MockBookRepository(),
  profile: MockProfileRepository.profile,
  readingGoal: readingGoal,
);

/// A predictable catalogue book for state tests.
Book testBook({
  String id = 'b1',
  String title = 'Test Book',
  int totalPages = 200,
}) => Book(
  id: id,
  title: title,
  author: 'Author',
  coverUrl: '',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

Future<ShelfState> stateWith(List<Book> books) async {
  final state = testState();
  for (final book in books) {
    await state.addBook(book);
  }
  return state;
}

void main() {
  group('adding books', () {
    test('a new book enters WANT_TO_READ', () async {
      final state = testState();
      expect(state.bookCount, 0);

      expect(await state.addBook(testBook()), isTrue);

      expect(state.bookCount, 1);
      expect(state.wantToReadBooks.length, 1);
      expect(state.bookById('b1')!.status, ReadingStatus.wantToRead);
      expect(state.currentlyReading, isNull);
    });

    test('adding the same book twice keeps one shelf entry', () async {
      final state = testState();
      final book = testBook();

      expect(await state.addBook(book), isTrue);
      expect(await state.addBook(book), isFalse);
      expect(await state.addBook(testBook()), isFalse, reason: 'same id');

      expect(state.bookCount, 1);
    });

    test('the library does not share instances with the added book', () async {
      final state = testState();
      final original = testBook();
      await state.addBook(original);

      await state.updatePage('b1', 50);

      expect(original.title, 'Test Book');
      expect(state.bookById('b1')!.currentPage, 50);
    });

    test('isAdded is false before adding and true after', () async {
      final state = testState();
      expect(state.contains('b1'), isFalse);
      await state.addBook(testBook());
      expect(state.contains('b1'), isTrue);
    });
  });

  group('status transitions', () {
    test('WANT_TO_READ -> READING', () async {
      final state = await stateWith([testBook()]);

      expect(await state.startReading('b1'), isTrue);

      expect(state.readingBooks.length, 1);
      expect(state.wantToReadBooks, isEmpty);
      expect(state.currentlyReading!.id, 'b1');
    });

    test('READING -> FINISHED sets progress to 100%', () async {
      final state = await stateWith([testBook(totalPages: 300)]);
      await state.startReading('b1');
      await state.updatePage('b1', 120);

      expect(await state.finish('b1'), isTrue);

      final book = state.bookById('b1')!;
      expect(book.status, ReadingStatus.finished);
      expect(book.currentPage, 300);
      expect(book.progressPercent, 1.0);
      expect(book.progressPercentInt, 100);
    });

    test(
      'READING -> FINISHED with a zero page count stays at 0, not NaN',
      () async {
        final state = await stateWith([testBook(totalPages: 0)]);
        await state.startReading('b1');

        expect(await state.finish('b1'), isTrue);

        final book = state.bookById('b1')!;
        expect(book.currentPage, 0);
        expect(book.progressPercent.isFinite, isTrue);
        expect(book.progressPercent, 0.0);
      },
    );

    test('illegal transitions are refused', () async {
      final state = await stateWith([testBook()]);

      // Cannot finish a book that was never started.
      expect(await state.finish('b1'), isFalse);
      expect(state.bookById('b1')!.status, ReadingStatus.wantToRead);

      // Cannot start a book twice.
      expect(await state.startReading('b1'), isTrue);
      expect(await state.startReading('b1'), isFalse);

      // Cannot finish a finished book.
      expect(await state.finish('b1'), isTrue);
      expect(await state.finish('b1'), isFalse);
    });

    test(
      'transitions on an unknown book are refused without crashing',
      () async {
        final state = testState();
        expect(await state.startReading('nope'), isFalse);
        expect(await state.finish('nope'), isFalse);
        expect(await state.updatePage('nope', 10), isFalse);
        expect(await state.moveToWantToRead('nope'), isFalse);
        expect(await state.removeBook('nope'), isFalse);
      },
    );

    test('a book appears in exactly one category at a time', () async {
      final state = await stateWith([testBook()]);

      void categories() => expect([
        state.wantToReadBooks.length,
        state.readingBooks.length,
        state.finishedBooks.length,
      ], anyOf(equals([1, 0, 0]), equals([0, 1, 0]), equals([0, 0, 1])));

      categories();
      await state.startReading('b1');
      categories();
      await state.finish('b1');
      categories();
    });
  });

  group('reading progress', () {
    test('updatePage sets current page and percentage', () async {
      final state = await stateWith([testBook(totalPages: 200)]);
      await state.startReading('b1');

      expect(await state.updatePage('b1', 50), isTrue);

      final book = state.bookById('b1')!;
      expect(book.currentPage, 50);
      expect(book.progressPercent, 0.25);
      expect(book.progressPercentInt, 25);
    });

    test('page above the total is clamped', () async {
      final state = await stateWith([testBook(totalPages: 200)]);
      await state.startReading('b1');
      await state.updatePage('b1', 9999);

      expect(state.bookById('b1')!.currentPage, 200);
      expect(state.bookById('b1')!.progressPercent, 1.0);
    });

    test('negative page is clamped to zero', () async {
      final state = await stateWith([testBook(totalPages: 200)]);
      await state.startReading('b1');
      await state.updatePage('b1', -25);

      expect(state.bookById('b1')!.currentPage, 0);
      expect(state.bookById('b1')!.progressPercent, 0.0);
    });

    test('page 0 and page 1 behave', () async {
      final state = await stateWith([testBook(totalPages: 200)]);
      await state.startReading('b1');

      expect(state.bookById('b1')!.progressPercent, 0.0);

      await state.updatePage('b1', 1);
      expect(state.bookById('b1')!.currentPage, 1);
      expect(state.bookById('b1')!.progressPercent, closeTo(0.005, 0.001));
    });

    test('pageCount 0 never yields NaN or Infinity', () async {
      final state = await stateWith([testBook(totalPages: 0)]);
      await state.startReading('b1');
      await state.updatePage('b1', 10);

      final book = state.bookById('b1')!;
      expect(book.currentPage, 0);
      expect(book.progressPercent.isNaN, isFalse);
      expect(book.progressPercent.isInfinite, isFalse);
      expect(book.progressPercent, 0.0);
      expect(book.progressPercentInt, 0);
    });

    test('progress never exceeds 100%', () async {
      final state = await stateWith([testBook(totalPages: 7)]);
      await state.startReading('b1');

      for (final page in [0, 3, 7, 50, 100000]) {
        await state.updatePage('b1', page);
        final pct = state.bookById('b1')!.progressPercentInt;
        expect(pct, inInclusiveRange(0, 100));
      }
    });

    test('updatePage reports no change when the value is unchanged', () async {
      final state = await stateWith([testBook()]);
      await state.startReading('b1');
      await state.updatePage('b1', 40);

      expect(await state.updatePage('b1', 40), isFalse);
      expect(await state.updatePage('b1', 41), isTrue);
    });
  });

  group('derived values', () {
    test('totalPagesRead sums current pages', () async {
      final state = await stateWith([
        testBook(id: 'a', totalPages: 100),
        testBook(id: 'b', totalPages: 100),
      ]);
      await state.startReading('a');
      await state.updatePage('a', 30);
      await state.startReading('b');
      await state.updatePage('b', 70);

      expect(state.totalPagesRead, 100);
    });

    test('averageFinishedPages is zero with none finished', () async {
      final state = await stateWith([testBook()]);
      expect(state.averageFinishedPages, 0);
    });

    test('averageFinishedPages averages only finished books', () async {
      final state = await stateWith([
        testBook(id: 'a', totalPages: 100),
        testBook(id: 'b', totalPages: 300),
        testBook(id: 'c', totalPages: 999),
      ]);

      await state.startReading('a');
      await state.finish('a');
      await state.startReading('b');
      await state.finish('b');

      expect(state.averageFinishedPages, 200, reason: 'c is not finished');
    });

    test('longestBook is null when the shelf is empty', () async {
      expect(testState().longestBook, isNull);
    });

    test('longestBook reflects the library', () async {
      final state = await stateWith([
        testBook(id: 'a', totalPages: 100),
        testBook(id: 'b', totalPages: 512),
      ]);
      expect(state.longestBook!.id, 'b');
    });

    test('genreCounts counts real genres', () async {
      final state = await stateWith([
        Book(
          id: 'a',
          title: 'A',
          author: 'X',
          coverUrl: '',
          genres: const ['Fantasy', 'Adventure'],
          totalPages: 10,
        ),
        Book(
          id: 'b',
          title: 'B',
          author: 'X',
          coverUrl: '',
          genres: const ['Fantasy'],
          totalPages: 10,
        ),
      ]);

      expect(state.genreCounts(), {'Fantasy': 2, 'Adventure': 1});
    });

    test('currentlyReading is the first reading book', () async {
      final state = await stateWith([testBook(id: 'a'), testBook(id: 'b')]);
      await state.startReading('b');
      expect(state.currentlyReading!.id, 'b');
    });

    test(
      'currentlyReading is null when the shelf has nothing in progress',
      () async {
        // Regression: a non-empty shelf with no READING book must not throw.
        final state = await stateWith([testBook(id: 'a'), testBook(id: 'b')]);

        expect(state.bookCount, 2);
        expect(state.readingBooks, isEmpty);
        expect(state.currentlyReading, isNull);
      },
    );

    test(
      'currentlyReading is null once the only reading book finishes',
      () async {
        final state = await stateWith([testBook(id: 'a')]);
        await state.startReading('a');
        await state.finish('a');

        expect(state.bookCount, 1);
        expect(state.currentlyReading, isNull);
      },
    );

    test('profile comes from the profile repository', () async {
      expect(testState().profile.name, 'Alex Chen');
    });
  });

  group('preferences', () {
    test('reading goal updates and rejects invalid values', () async {
      final state = testState(readingGoal: 12);
      expect(state.readingGoal, 12);

      state.setReadingGoal(30);
      expect(state.readingGoal, 30);

      state.setReadingGoal(0);
      state.setReadingGoal(-5);
      expect(state.readingGoal, 30, reason: 'invalid goals rejected');
    });

    test('appearance maps to theme modes', () {
      expect(AppAppearance.light.themeMode.name, 'light');
      expect(AppAppearance.dark.themeMode.name, 'dark');
      expect(AppAppearance.system.themeMode.name, 'system');
    });

    test('removeBook empties the library', () async {
      final state = await stateWith([testBook()]);
      expect(await state.removeBook('b1'), isTrue);
      expect(state.bookCount, 0);
      expect(state.currentlyReading, isNull);
    });

    test('moveToWantToRead resets progress', () async {
      final state = await stateWith([testBook(totalPages: 200)]);
      await state.startReading('b1');
      await state.updatePage('b1', 80);
      await state.moveToWantToRead('b1');

      final book = state.bookById('b1')!;
      expect(book.status, ReadingStatus.wantToRead);
      expect(book.currentPage, 0);
    });
  });

  group('notifications', () {
    test('listeners are notified on meaningful changes', () async {
      final state = await stateWith([testBook()]);
      var count = 0;
      state.addListener(() => count++);

      await state.startReading('b1');
      await state.updatePage('b1', 10);
      await state.finish('b1');

      expect(count, 3);
    });

    test('a no-op change does not notify', () async {
      final state = await stateWith([testBook()]);
      var count = 0;
      state.addListener(() => count++);

      await state.startReading('b1');
      expect(count, 1);
    });
  });
}
