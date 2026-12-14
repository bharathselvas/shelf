import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

/// A clock the test drives by hand, so every timestamp in this file is exact.
class _Clock {
  _Clock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration by) => now = now.add(by);
}

Book _book(String id, {int? totalPages = 320}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction'],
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
  late DateTime today;

  Future<void> build([List<ShelfBook>? library]) async {
    today = DateTime(2026, 10, 8, 14);
    clock = _Clock(today.toUtc());
    sessions = MockReadingSessionRepository();
    state = ShelfState(
      shelfRepository: MockShelfRepository(seed: library ?? const []),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: sessions,
      nowFn: clock.call,
    );
    await state.init();
  }

  group('addSession', () {
    test('persists a session and derives pages and duration', () async {
      await build([_entry('b1')]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21, 30),
        startPage: 40,
        endPage: 95,
      );

      expect(ok, isTrue);
      final stored = await sessions.allSessions();
      expect(stored, hasLength(1));
      expect(stored.single.bookId, 'b1');
      expect(stored.single.pagesRead, 55);
      expect(stored.single.duration, const Duration(minutes: 90));
      expect(state.lastFailureMessage, isNull);
    });

    test('a zero-page session is still valid — the time was real', () async {
      await build([_entry('b1')]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 20, 20),
        startPage: 40,
        endPage: 40,
      );

      expect(ok, isTrue);
      expect((await sessions.allSessions()).single.pagesRead, 0);
    });

    test('rejects a session for a book that is not on the shelf', () async {
      await build([_entry('b1')]);

      final ok = await state.addSession(
        bookId: 'ghost',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 0,
        endPage: 10,
      );

      expect(ok, isFalse);
      expect(state.lastValidationError, ShelfValidationError.unknownBook);
      expect(await sessions.allSessions(), isEmpty);
    });

    test('rejects an end time at or before the start', () async {
      await build([_entry('b1')]);

      final backwards = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 21),
        endTime: DateTime(2026, 10, 7, 20),
        startPage: 0,
        endPage: 10,
      );
      expect(backwards, isFalse);
      expect(state.lastValidationError, ShelfValidationError.endBeforeStart);

      final sameInstant = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 20),
        startPage: 0,
        endPage: 10,
      );
      expect(sameInstant, isFalse);
      expect(await sessions.allSessions(), isEmpty);
    });

    test('rejects negative pages', () async {
      await build([_entry('b1')]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: -5,
        endPage: 10,
      );

      expect(ok, isFalse);
      expect(state.lastValidationError, ShelfValidationError.negativePage);
    });

    test('rejects an end page before the start page', () async {
      await build([_entry('b1')]);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 100,
        endPage: 20,
      );

      expect(ok, isFalse);
      expect(
        state.lastValidationError,
        ShelfValidationError.endPageBeforeStartPage,
      );
      expect(await sessions.allSessions(), isEmpty);
    });

    test('a manual entry does not disturb the running session', () async {
      await build([_entry('b1')]);
      expect(await state.startReadingSession('b1'), isTrue);

      final ok = await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 1, 20),
        endTime: DateTime(2026, 10, 1, 21),
        startPage: 10,
        endPage: 30,
      );

      expect(ok, isTrue);
      // The live session is untouched and still open; the manual entry is a
      // separate record about the past.
      expect(state.activeSession, isNotNull);
      expect(await sessions.allSessions(), hasLength(1));
      expect((await sessions.allSessions()).single.startPage, 10);
    });

    test('fails cleanly when the backend has no session storage', () async {
      clock = _Clock(DateTime(2026, 10, 8, 14).toUtc());
      final stateless = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        nowFn: clock.call,
      );

      final ok = await stateless.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 0,
        endPage: 10,
      );

      expect(ok, isFalse);
      expect(stateless.lastValidationError, ShelfValidationError.unsupported);
    });
  });

  group('updateSession', () {
    late ReadingSession stored;

    setUp(() async {
      await build([_entry('b1')]);
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 40,
        endPage: 60,
      );
      stored = (await sessions.allSessions()).single;
    });

    test('recalculates derived values from the edited fields', () async {
      final ok = await state.updateSession(
        id: stored.id,
        startTime: DateTime(2026, 10, 5, 9),
        endTime: DateTime(2026, 10, 5, 11, 15),
        startPage: 10,
        endPage: 75,
      );

      expect(ok, isTrue);
      final updated = await sessions.getSession(stored.id);
      expect(updated, isNotNull);
      expect(updated!.startPage, 10);
      expect(updated.endPage, 75);
      // Derived, so they follow the edit with no separate refresh.
      expect(updated.pagesRead, 65);
      expect(updated.duration, const Duration(hours: 2, minutes: 15));
      // The id is stable across an edit.
      expect(updated.id, stored.id);
    });

    test('rejects an unknown session id', () async {
      final ok = await state.updateSession(
        id: 'no-such-session',
        startTime: DateTime(2026, 10, 5, 9),
        endTime: DateTime(2026, 10, 5, 10),
        startPage: 0,
        endPage: 5,
      );

      expect(ok, isFalse);
      expect(state.lastValidationError, ShelfValidationError.sessionNotFound);
    });

    test(
      'rejects invalid times and pages without changing the record',
      () async {
        await state.updateSession(
          id: stored.id,
          startTime: DateTime(2026, 10, 5, 9),
          endTime: DateTime(2026, 10, 5, 8),
          startPage: 0,
          endPage: 5,
        );
        expect(state.lastValidationError, ShelfValidationError.endBeforeStart);

        await state.updateSession(
          id: stored.id,
          startTime: DateTime(2026, 10, 5, 9),
          endTime: DateTime(2026, 10, 5, 10),
          startPage: 50,
          endPage: 5,
        );
        expect(
          state.lastValidationError,
          ShelfValidationError.endPageBeforeStartPage,
        );

        // Untouched.
        final unchanged = await sessions.getSession(stored.id);
        expect(unchanged!.startPage, 40);
        expect(unchanged.endPage, 60);
      },
    );
  });

  group('deleteSession', () {
    test('removes it and is immediately reflected in history', () async {
      await build([_entry('b1')]);
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 0,
        endPage: 30,
      );
      final id = (await sessions.allSessions()).single.id;

      expect(await state.deleteSession(id), isTrue);

      expect(await sessions.allSessions(), isEmpty);
      expect(await state.recentHistory(), isEmpty);
      expect(await state.bookHistory('b1'), isEmpty);
    });

    test('reports a missing session instead of silently succeeding', () async {
      await build([_entry('b1')]);
      expect(await state.deleteSession('nope'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.sessionNotFound);
    });

    test('deleting one of several leaves the rest intact', () async {
      await build([_entry('b1')]);
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 6, 20),
        endTime: DateTime(2026, 10, 6, 21),
        startPage: 0,
        endPage: 10,
      );
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 10,
        endPage: 30,
      );
      final all = await sessions.allSessions();
      // Oldest first, so this removes the 6 Oct session and leaves the 7 Oct one.
      await state.deleteSession(all.first.id);

      final remaining = await sessions.allSessions();
      expect(remaining, hasLength(1));
      expect(remaining.single.startPage, 10);
      expect(remaining.single.endedAt.toLocal().day, 7);
    });
  });

  group('derived surfaces after CRUD', () {
    test('analytics, streaks and book stats all follow a delete', () async {
      await build([_entry('b1'), _entry('b2')]);

      // A four-day streak ending today.
      for (final day in [5, 6, 7, 8]) {
        await state.addSession(
          bookId: day.isEven ? 'b1' : 'b2',
          startTime: DateTime(2026, 10, day, 20),
          endTime: DateTime(2026, 10, day, 21),
          startPage: 0,
          endPage: 10,
        );
      }

      expect((await state.streak()).current, 4);
      expect((await state.allSessions()).length, 4);

      final todays = (await state.allSessions())
          .where((s) => s.startedAt.toLocal().day == 8)
          .toList();
      await state.deleteSession(todays.single.id);

      // One fewer session, and the streak now ends yesterday rather than today.
      expect((await state.allSessions()).length, 3);
      final streak = await state.streak();
      expect(streak.current, 3);
      expect(streak.currentIncludesToday, isFalse);
      expect(streak.isAtRisk, isTrue);
    });

    test('book stats reflect an edited session immediately', () async {
      await build([_entry('b1')]);
      await state.addSession(
        bookId: 'b1',
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 10,
        endPage: 30,
      );
      final id = (await sessions.allSessions()).single.id;
      expect((await state.bookStats('b1')).pagesRead, 20);

      await state.updateSession(
        id: id,
        startTime: DateTime(2026, 10, 7, 20),
        endTime: DateTime(2026, 10, 7, 21),
        startPage: 10,
        endPage: 80,
      );

      final stats = await state.bookStats('b1');
      expect(stats.pagesRead, 70);
      expect(stats.sessionCount, 1);
    });
  });
}
