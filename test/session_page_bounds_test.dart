import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

Book _book(String id, {int? totalPages}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

ShelfBook _entry(String id, {int? totalPages}) =>
    ShelfBook(book: _book(id, totalPages: totalPages));

final _start = DateTime.utc(2026, 10, 8, 19);
final _end = DateTime.utc(2026, 10, 8, 20);

Future<ShelfState> _stateWith(List<ShelfBook> library) async {
  final state = ShelfState(
    shelfRepository: MockShelfRepository(seed: library),
    bookRepository: MockBookRepository(),
    profile: MockProfileRepository.profile,
    sessionRepository: MockReadingSessionRepository(),
    nowFn: () => DateTime.utc(2026, 10, 8, 21),
  );
  await state.init();
  return state;
}

/// A recorded session cannot claim pages the book does not have.
///
/// Before this, `addSession` validated ordering and negativity but never the
/// upper bound, so "Pages 400 → 500" could be stored against a 320-page book.
/// `pagesRead` is derived as `endPage - startPage`, so those pages were then
/// summed into every aggregate and per-book statistic — an impossible record
/// quietly inflating the reader's history.
void main() {
  group('a session cannot record pages beyond the end of the book', () {
    test('rejects an end page past a known book length', () async {
      final state = await _stateWith([_entry('b1', totalPages: 320)]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 400,
        endPage: 500,
      );

      expect(ok, isFalse, reason: 'a 320-page book cannot have page 500');
      expect(state.lastFailureMessage, isNotNull);
      expect(await state.bookHistory('b1'), isEmpty);
    });

    test('rejects a start page past a known book length', () async {
      final state = await _stateWith([_entry('b1', totalPages: 320)]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 321,
        endPage: 400,
      );

      expect(ok, isFalse);
      expect(await state.bookHistory('b1'), isEmpty);
    });

    test('accepts a session ending exactly on the last page', () async {
      final state = await _stateWith([_entry('b1', totalPages: 320)]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 300,
        endPage: 320,
      );

      expect(
        ok,
        isTrue,
        reason: 'page 320 of 320 is the boundary, not an error',
      );
      expect(await state.bookHistory('b1'), hasLength(1));
    });

    test('accepts any page when the book length is unknown', () async {
      // An unknown length cannot be enforced against. Guessing a ceiling here
      // would reject legitimate records.
      final state = await _stateWith([_entry('b1')]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 400,
        endPage: 500,
      );

      expect(ok, isTrue);
      expect(await state.bookHistory('b1'), hasLength(1));
    });

    test(
      'rejects an edit that pushes a session past the book length',
      () async {
        final state = await _stateWith([_entry('b1', totalPages: 320)]);
        await state.addSession(
          bookId: 'b1',
          startTime: _start,
          endTime: _end,
          startPage: 10,
          endPage: 60,
        );
        final existing = (await state.bookHistory('b1')).single;

        final ok = await state.updateSession(
          id: existing.id,
          startTime: _start,
          endTime: _end,
          startPage: 100,
          endPage: 999,
        );

        expect(ok, isFalse);
        // The stored session must be untouched by a rejected edit.
        final after = (await state.bookHistory('b1')).single;
        expect(after.startPage, 10);
        expect(after.endPage, 60);
      },
    );

    test('a rejected session leaves the page aggregates untouched', () async {
      final state = await _stateWith([_entry('b1', totalPages: 320)]);

      await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 400,
        endPage: 500,
      );

      final totals = await state.readingTotals();
      expect(totals, isNotNull);
      expect(
        totals!.pagesRead,
        0,
        reason: 'a rejected session cannot add pages',
      );
      expect(totals.sessionCount, 0);
    });

    test('still rejects ordering problems first', () async {
      // The existing validations must not be weakened by the new bound.
      final state = await _stateWith([_entry('b1', totalPages: 320)]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 100,
        endPage: 50,
      );

      expect(ok, isFalse);
      expect(await state.bookHistory('b1'), isEmpty);
    });

    test('a finished book can still record a valid final session', () async {
      final state = await _stateWith([
        ShelfBook(
          book: _book('b1', totalPages: 320),
          status: ReadingStatus.finished,
          currentPage: 320,
        ),
      ]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: _start,
        endTime: _end,
        startPage: 300,
        endPage: 320,
      );

      expect(ok, isTrue);
    });
  });
}
