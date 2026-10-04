import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/data/mock/mock_book_repository.dart';
import 'package:shelf/data/mock/mock_profile_repository.dart';
import 'package:shelf/data/mock/mock_shelf_repository.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';

/// Repository contracts against the in-memory backend.
Book book({String id = 'b1', String title = 'Test Book'}) => Book(
  id: id,
  title: title,
  author: 'Author',
  coverUrl: '',
  genres: const ['Fiction'],
  totalPages: 200,
);

void main() {
  group('MockBookRepository', () {
    test('catalogue holds eight books', () async {
      final repo = MockBookRepository();
      expect((await repo.getCatalogue()).length, 8);
    });

    test('search matches title, author and genre', () async {
      final repo = MockBookRepository();

      final byTitle = await repo.searchBooks('silent');
      expect(byTitle.map((b) => b.title), ['Silent Woods']);

      final byGenre = await repo.searchBooks('mystery');
      expect(byGenre.map((b) => b.title), ['Silent Woods']);

      expect(await repo.searchBooks('zzzznotfound'), isEmpty);
    });

    test('empty query returns the whole catalogue', () async {
      final repo = MockBookRepository();
      expect((await repo.searchBooks('  ')).length, 8);
    });

    test('getBook finds by id and misses cleanly', () async {
      final repo = MockBookRepository();
      expect((await repo.getBook('book-003'))!.title, 'Silent Woods');
      expect(await repo.getBook('nope'), isNull);
    });

    test('catalogue copies are independent', () async {
      final repo = MockBookRepository();
      final first = await repo.getCatalogue();
      first[0].genres.add('Mutated');
      expect((await repo.getCatalogue())[0].genres, isNot(contains('Mutated')));
    });
  });

  group('MockShelfRepository', () {
    test('starts empty and shelves as WANT_TO_READ', () async {
      final repo = MockShelfRepository();
      expect(await repo.getShelf(), isEmpty);

      expect(await repo.addBook(book()), isTrue);

      final entry = await repo.getEntry('b1');
      expect(entry!.status, ReadingStatus.wantToRead);
      expect(entry.currentPage, 0);
    });

    test('prevents duplicates', () async {
      final repo = MockShelfRepository();
      expect(await repo.addBook(book()), isTrue);
      expect(await repo.addBook(book()), isFalse);
      expect((await repo.getShelf()).length, 1);
    });

    test('does not share instances with the added book', () async {
      final repo = MockShelfRepository();
      final original = book();
      await repo.addBook(original);
      await repo.updateProgress('b1', 50);

      expect(original.title, 'Test Book');
      expect((await repo.getEntry('b1'))!.currentPage, 50);
    });

    test('status transitions apply domain invariants', () async {
      final repo = MockShelfRepository();
      await repo.addBook(book());

      expect(await repo.updateStatus('b1', ReadingStatus.reading), isTrue);
      await repo.updateProgress('b1', 40);
      expect(await repo.updateStatus('b1', ReadingStatus.finished), isTrue);

      final entry = await repo.getEntry('b1');
      expect(entry!.status, ReadingStatus.finished);
      expect(entry.currentPage, 200);
    });

    test('progress clamps and reports no-ops', () async {
      final repo = MockShelfRepository();
      await repo.addBook(book());

      expect(await repo.updateProgress('b1', 9999), isTrue);
      expect((await repo.getEntry('b1'))!.currentPage, 200);
      expect(await repo.updateProgress('b1', 9999), isFalse);

      expect(await repo.updateProgress('b1', -5), isTrue);
      expect((await repo.getEntry('b1'))!.currentPage, 0);
    });

    test('unknown books fail cleanly', () async {
      final repo = MockShelfRepository();
      expect(await repo.getEntry('nope'), isNull);
      expect(await repo.updateStatus('nope', ReadingStatus.reading), isFalse);
      expect(await repo.updateProgress('nope', 10), isFalse);
      expect(await repo.removeBook('nope'), isFalse);
    });

    test('removeBook deletes the entry', () async {
      final repo = MockShelfRepository();
      await repo.addBook(book());
      expect(await repo.removeBook('b1'), isTrue);
      expect(await repo.getShelf(), isEmpty);
    });
  });

  group('MockProfileRepository', () {
    test('returns the reader identity', () async {
      const repo = MockProfileRepository();
      final profile = await repo.getProfile();
      expect(profile.id, 'user-001');
      expect(profile.name, 'Alex Chen');
    });
  });
}
