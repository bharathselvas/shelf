import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/repositories/shelf_repository.dart';

import 'test_state.dart';

Book book({String id = 'b1'}) => Book(
  id: id,
  title: 'Test Book',
  author: 'Author',
  coverUrl: '',
  genres: const ['Fiction', 'Adventure'],
  totalPages: 200,
);

/// A shelf backend that explodes on demand, standing in for a backend
/// outage the application layer must survive without crashing widgets.
class ExplodingShelfRepository implements ShelfRepository {
  ExplodingShelfRepository(this.inner, {this.explode = true});

  final ShelfRepository inner;
  bool explode;

  @override
  Future<List<ShelfBook>> getShelf() =>
      explode ? throw StateError('backend down') : inner.getShelf();

  @override
  Future<ShelfBook?> getEntry(String bookId) => inner.getEntry(bookId);

  @override
  Future<bool> addBook(Book book) =>
      explode ? throw StateError('backend down') : inner.addBook(book);

  @override
  Future<bool> updateStatus(String bookId, ReadingStatus status) =>
      inner.updateStatus(bookId, status);

  @override
  Future<bool> updateProgress(String bookId, int page) =>
      inner.updateProgress(bookId, page);

  @override
  Future<bool> updateBookCover(String bookId, String coverUrl) =>
      inner.updateBookCover(bookId, coverUrl);

  @override
  Future<bool> updateBookAcquisition({
    required String bookId,
    required String source,
    required double? price,
    required String currency,
    required DateTime? acquiredDate,
  }) => inner.updateBookAcquisition(
    bookId: bookId,
    source: source,
    price: price,
    currency: currency,
    acquiredDate: acquiredDate,
  );

  @override
  Future<bool> updateTotalPages(String bookId, int totalPages) =>
      inner.updateTotalPages(bookId, totalPages);

  @override
  Future<bool> updateGenres(String bookId, List<String> genres) =>
      inner.updateGenres(bookId, genres);

  @override
  Future<bool> removeBook(String bookId) => inner.removeBook(bookId);
}

ShelfState stateOver(ShelfRepository shelf) => ShelfState(
  shelfRepository: shelf,
  bookRepository: MockBookRepository(),
  profile: MockProfileRepository.profile,
);

void main() {
  group('initialization', () {
    test('init loads the shelf snapshot and marks ready', () async {
      final shelf = MockShelfRepository();
      final state = stateOver(shelf);
      expect(state.initialized, isFalse);

      await shelf.addBook(book());
      await state.init();

      expect(state.initialized, isTrue);
      expect(state.initError, isNull);
      expect(state.bookCount, 1);
      expect(state.profile.name, 'Alex Chen');
    });

    test('init failure is exposed, not thrown', () async {
      final backend = ExplodingShelfRepository(MockShelfRepository());
      final state = stateOver(backend);

      await state.init();

      expect(state.initialized, isFalse);
      expect(state.initError, isNotNull);
      expect(state.bookCount, 0);
    });

    test('init retry succeeds once the backend recovers', () async {
      final backend = ExplodingShelfRepository(MockShelfRepository());
      final state = stateOver(backend);
      await state.init();
      expect(state.initError, isNotNull);

      backend.explode = false;
      await state.init();

      expect(state.initialized, isTrue);
      expect(state.initError, isNull);
    });
  });

  group('search coordination', () {
    test('search goes through the book repository', () async {
      final state = testMocks();

      expect((await state.searchBooks('silent')).map((b) => b.title), [
        'Silent Woods',
      ]);
      expect(await state.searchBooks('zzzznotfound'), isEmpty);
      expect((await state.searchBooks('')).length, 8);
    });
  });

  group('failure containment', () {
    test('unexpected backend errors fail safe with lastError', () async {
      final state = stateOver(ExplodingShelfRepository(MockShelfRepository()));
      var notifications = 0;
      state.addListener(() => notifications++);

      expect(await state.addBook(book()), isFalse);

      expect(state.lastError, isNotNull);
      expect(state.bookCount, 0);
      expect(notifications, 0);
    });

    test('lastError clears on the next operation', () async {
      final backend = ExplodingShelfRepository(MockShelfRepository());
      final state = stateOver(backend);
      expect(await state.addBook(book()), isFalse);
      expect(state.lastError, isNotNull);

      backend.explode = false;
      expect(await state.addBook(book()), isTrue);
      expect(state.lastError, isNull);
      expect(state.bookCount, 1);
    });

    test('expected rejections do not touch lastError', () async {
      final state = testMocks();
      await state.addBook(book());

      expect(
        await state.addBook(book()),
        isFalse,
        reason: 'duplicate is expected, not exceptional',
      );
      expect(state.lastError, isNull);
    });
  });

  group('single source of truth', () {
    test('one mutation is visible through every query path', () async {
      final state = testMocks();
      await state.addBook(book());
      await state.startReading('b1');
      await state.updatePage('b1', 100);

      // Home, Shelf, BookDetail and Profile all read these same paths.
      expect(state.currentlyReading!.id, 'b1');
      expect(state.readingBooks.map((b) => b.id), ['b1']);
      expect(state.bookById('b1')!.currentPage, 100);
      expect(state.totalPagesRead, 100);
      expect(state.genreCounts(), {'Fiction': 1, 'Adventure': 1});
      expect(state.longestBook!.id, 'b1');
      expect(state.finishedBooks, isEmpty);
      expect(state.wantToReadBooks, isEmpty);
    });

    test('shelf lists cannot be mutated behind the state', () async {
      final state = testMocks();
      await state.addBook(book());

      expect(
        () => state.allBooks.add(ShelfBook(book: book(id: 'x'))),
        throwsUnsupportedError,
      );
      final counts = state.genreCounts();
      counts['Fiction'] = 99;
      expect(state.genreCounts(), {
        'Fiction': 1,
        'Adventure': 1,
      }, reason: 'genre map is a fresh copy per call');
      expect(state.bookCount, 1);
    });

    test('genre lists cannot be mutated behind the state', () async {
      final state = testMocks();
      await state.addBook(book());

      expect(
        () => state.bookById('b1')!.genres.add('Horror'),
        throwsUnsupportedError,
      );
      expect(state.genreCounts(), {'Fiction': 1, 'Adventure': 1});
    });
  });

  group('disposal', () {
    test('notifications after dispose are dropped, not thrown', () async {
      final state = testMocks();
      state.dispose();

      // Must not throw even though listeners would fire.
      state.appearance = AppAppearance.dark;
      await state.init();
      expect(state.appearance, AppAppearance.dark);
    });
  });
}
