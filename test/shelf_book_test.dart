import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';

/// Domain invariants: progress maths, clamping, finished state, zero pages.
Book book({int totalPages = 200}) => Book(
  id: 'b1',
  title: 'Test Book',
  author: 'Author',
  coverUrl: '',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

void main() {
  group('page clamping', () {
    test('constructor clamps an out-of-range page', () {
      expect(ShelfBook(book: book(totalPages: 100)).currentPage, 0);
      expect(
        ShelfBook(
          book: book(totalPages: 100),
          currentPage: 500,
        ).currentPage,
        100,
      );
      expect(
        ShelfBook(
          book: book(totalPages: 100),
          currentPage: -5,
        ).currentPage,
        0,
      );
    });

    test('withProgress clamps both directions', () {
      final entry = ShelfBook(book: book(totalPages: 100));
      expect(entry.withProgress(999).currentPage, 100);
      expect(entry.withProgress(-1).currentPage, 0);
    });
  });

  group('progress calculation', () {
    test('reports page, total and percentage', () {
      final entry = ShelfBook(
        book: book(totalPages: 200),
        status: ReadingStatus.reading,
        currentPage: 50,
      );
      expect(entry.progressPercent, 0.25);
      expect(entry.progressPercentInt, 25);
      expect(entry.progressLabel, '50 of 200 pages (25%)');
    });

    test('never exceeds 100% and never NaN', () {
      final entry = ShelfBook(
        book: book(totalPages: 7),
        status: ReadingStatus.reading,
        currentPage: 7,
      );
      expect(entry.progressPercent, 1.0);
      expect(entry.progressPercentInt, 100);
    });

    test('zero page count is safe', () {
      final entry = ShelfBook(book: book(totalPages: 0));
      expect(entry.progressPercent, 0.0);
      expect(entry.progressPercentInt, 0);
      expect(entry.progressPercent.isNaN, isFalse);
      expect(entry.withProgress(10).currentPage, 0);
    });
  });

  group('status invariants', () {
    test('finishing snaps progress to the full page count', () {
      final entry = ShelfBook(
        book: book(totalPages: 300),
        status: ReadingStatus.reading,
        currentPage: 120,
      ).withStatus(ReadingStatus.finished);

      expect(entry.status, ReadingStatus.finished);
      expect(entry.currentPage, 300);
      expect(entry.progressPercentInt, 100);
    });

    test('finishing a zero-page book stays at 0, not NaN', () {
      final entry = ShelfBook(
        book: book(totalPages: 0),
        status: ReadingStatus.reading,
      ).withStatus(ReadingStatus.finished);

      expect(entry.currentPage, 0);
      expect(entry.progressPercent, 0.0);
    });

    test('moving back to want-to-read resets progress', () {
      final entry = ShelfBook(
        book: book(totalPages: 200),
        status: ReadingStatus.reading,
        currentPage: 80,
      ).withStatus(ReadingStatus.wantToRead);

      expect(entry.status, ReadingStatus.wantToRead);
      expect(entry.currentPage, 0);
    });

    test('starting preserves staged progress', () {
      final entry = ShelfBook(
        book: book(totalPages: 200),
        currentPage: 40,
      ).withStatus(ReadingStatus.reading);

      expect(entry.currentPage, 40);
    });
  });

  group('immutability', () {
    test('transitions return new instances', () {
      final original = ShelfBook(book: book(totalPages: 200));
      final moved = original.withProgress(42);

      expect(original.currentPage, 0);
      expect(moved.currentPage, 42);
      expect(identical(original.book, moved.book), isTrue);
    });

    test('book copy does not share the genres list', () {
      final a = Book(
        id: 'x',
        title: 'x',
        author: 'y',
        coverUrl: '',
        genres: ['Fiction'],
        totalPages: 10,
      );
      final b = a.copy();
      b.genres.add('New');
      expect(a.genres, ['Fiction']);
    });
  });
}
