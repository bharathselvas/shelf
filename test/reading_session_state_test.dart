import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/active_reading_session.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

/// A clock the test drives by hand, so every timestamp in this file is exact
/// and nothing waits on the wall clock.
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
  int? totalPages = 320,
}) => ShelfBook(
  book: _book(id, totalPages: totalPages),
  status: status,
  currentPage: currentPage,
);

void main() {
  late _Clock clock;
  late MockReadingSessionRepository sessions;
  late ShelfState state;

  /// Builds state over a fixed library. Pass an empty seed for a bare state.
  Future<void> build([List<ShelfBook>? library]) async {
    clock = _Clock(DateTime.utc(2026, 10, 7, 22, 32));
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

  /// Runs a complete session for [bookId]: start, move the page, end.
  Future<void> recordSession(
    String bookId, {
    required int page,
    required int minutes,
  }) async {
    await state.startReadingSession(bookId);
    clock.advance(Duration(minutes: minutes));
    await state.updatePage(bookId, page);
    await state.endReadingSession();
    // Keep subsequent sessions distinct in time.
    clock.advance(const Duration(minutes: 1));
  }

  group('starting a session', () {
    test(
      'records the current page and start time without resetting progress',
      () async {
        await build([_entry('b1', currentPage: 120)]);
        clock.advance(const Duration(hours: 1));

        expect(await state.startReadingSession('b1'), isTrue);

        final active = state.activeSession;
        expect(active, isNotNull);
        expect(active!.bookId, 'b1');
        expect(active.startPage, 120);
        expect(active.startedAt, clock.now.toUtc());
        expect(active.startedAt.isUtc, isTrue);
        // Progress untouched.
        expect(state.bookById('b1')!.currentPage, 120);
        expect(
          await sessions.recentSessions(),
          isEmpty,
          reason: 'nothing recorded yet',
        );
      },
    );

    test('starts at page zero when no progress has been made', () async {
      await build([_entry('b1', currentPage: 0)]);
      expect(await state.startReadingSession('b1'), isTrue);
      expect(state.activeSession!.startPage, 0);
    });

    test(
      'moves a WANT_TO_READ book through the existing legal transition',
      () async {
        await build([_entry('b1', status: ReadingStatus.wantToRead)]);

        expect(await state.startReadingSession('b1'), isTrue);

        expect(state.bookById('b1')!.status, ReadingStatus.reading);
        expect(state.activeSession!.bookId, 'b1');
      },
    );

    test('refuses a FINISHED book and opens nothing', () async {
      await build([
        _entry('b1', status: ReadingStatus.finished, currentPage: 320),
      ]);

      expect(await state.startReadingSession('b1'), isFalse);
      expect(state.activeSession, isNull);
    });

    test('refuses an unknown book and opens nothing', () async {
      await build([_entry('b1')]);
      expect(await state.startReadingSession('ghost'), isFalse);
      expect(state.activeSession, isNull);
    });

    test('works for a book with an unknown page count', () async {
      await build([_entry('b1', totalPages: null, currentPage: 40)]);

      expect(await state.startReadingSession('b1'), isTrue);
      expect(state.activeSession!.startPage, 40);
      // The null page count stays null — never invented.
      expect(state.bookById('b1')!.totalPages, isNull);
    });

    test('notifies listeners so the UI can show the open session', () async {
      await build([_entry('b1')]);
      var notifications = 0;
      state.addListener(() => notifications++);

      await state.startReadingSession('b1');
      expect(notifications, greaterThan(0));
    });
  });

  group('only one session at a time', () {
    test(
      'a second start is refused and the first session is untouched',
      () async {
        await build([_entry('b1'), _entry('b2')]);
        clock.advance(const Duration(minutes: 5));
        await state.startReadingSession('b1');
        final first = state.activeSession!;

        clock.advance(const Duration(minutes: 10));
        expect(await state.startReadingSession('b2'), isFalse);

        // The open session is neither replaced nor silently terminated.
        expect(state.activeSession, same(first));
        expect(state.activeSession!.bookId, 'b1');
        expect(state.activeSession!.startedAt, first.startedAt);
        expect(state.lastError, isNotNull);
        expect(await sessions.recentSessions(), isEmpty);
      },
    );

    test('the refusal names the book still being read', () async {
      await build([_entry('b1'), _entry('b2')]);
      await state.startReadingSession('b1');
      await state.startReadingSession('b2');
      expect(state.lastError.toString(), contains('Book b1'));
    });

    test('a new session can start once the first has ended', () async {
      await build([_entry('b1'), _entry('b2')]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 30));
      await state.updatePage('b1', 150);
      expect(await state.endReadingSession(), isTrue);

      expect(state.activeSession, isNull);
      expect(await state.startReadingSession('b2'), isTrue);
      expect(state.activeSession!.bookId, 'b2');
    });
  });

  group('page progress during a session', () {
    test('a page change does not fabricate a session', () async {
      await build([_entry('b1', currentPage: 10)]);
      clock.advance(const Duration(minutes: 5));
      await state.updatePage('b1', 42);
      clock.advance(const Duration(minutes: 5));
      await state.updatePage('b1', 43);

      expect(state.activeSession, isNull);
      expect(await sessions.recentSessions(), isEmpty);
      expect(state.bookById('b1')!.currentPage, 43);
    });

    test('currentPage stays authoritative while the session is open', () async {
      await build([_entry('b1', currentPage: 100)]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 20));
      await state.updatePage('b1', 147);

      expect(state.bookById('b1')!.currentPage, 147);
      expect(state.activeSession!.startPage, 100);
      expect(state.activeSession!.pagesReadSoFar(147), 47);
    });

    test('progress stays clamped by the existing invariant', () async {
      await build([_entry('b1', totalPages: 320, currentPage: 300)]);
      await state.updatePage('b1', 9999);
      expect(state.bookById('b1')!.currentPage, 320);
    });
  });

  group('ending a session', () {
    test('persists one session with the pages actually covered', () async {
      await build([_entry('b1', currentPage: 120)]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 41));
      await state.updatePage('b1', 147);

      expect(await state.endReadingSession(), isTrue);

      final stored = await sessions.recentSessions();
      expect(stored, hasLength(1));
      expect(stored.single.bookId, 'b1');
      expect(stored.single.startPage, 120);
      expect(stored.single.endPage, 147);
      expect(stored.single.pagesRead, 27);
      expect(stored.single.duration, const Duration(minutes: 41));
      expect(state.activeSession, isNull);
    });

    test('a session read no pages is still valid history', () async {
      await build([_entry('b1', currentPage: 207)]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 12));

      expect(await state.endReadingSession(), isTrue);
      final stored = (await sessions.recentSessions()).single;
      expect(stored.startPage, 207);
      expect(stored.endPage, 207);
      expect(stored.pagesRead, 0);
      expect(stored.duration, const Duration(minutes: 12));
    });

    test(
      'moving backwards records zero pages rather than a negative count',
      () async {
        await build([_entry('b1', currentPage: 200)]);
        await state.startReadingSession('b1');
        clock.advance(const Duration(minutes: 5));
        await state.updatePage('b1', 150);

        expect(await state.endReadingSession(), isTrue);
        final stored = (await sessions.recentSessions()).single;
        expect(stored.startPage, 200);
        expect(stored.endPage, 200);
        expect(stored.pagesRead, 0);
      },
    );

    test(
      'a clock that has not advanced still yields a valid session',
      () async {
        await build([_entry('b1', currentPage: 10)]);
        await state.startReadingSession('b1');
        // Same instant — started and ended without the clock moving.
        expect(await state.endReadingSession(), isTrue);

        final stored = (await sessions.recentSessions()).single;
        expect(stored.endedAt.isAfter(stored.startedAt), isTrue);
        expect(stored.duration.inMicroseconds, greaterThanOrEqualTo(1));
      },
    );

    test('a clock stepped backwards still yields a valid session', () async {
      await build([_entry('b1', currentPage: 10)]);
      await state.startReadingSession('b1');
      clock.now = clock.now.subtract(const Duration(minutes: 5));

      expect(await state.endReadingSession(), isTrue);
      final stored = (await sessions.recentSessions()).single;
      expect(stored.endedAt.isAfter(stored.startedAt), isTrue);
      expect(stored.endPage, 10);
    });

    test('ending with nothing open is a no-op, not an error', () async {
      await build([_entry('b1')]);
      expect(await state.endReadingSession(), isFalse);
      expect(state.lastError, isNull);
      expect(await sessions.recentSessions(), isEmpty);
    });

    test('two sessions on the same book get distinct ids', () async {
      await build([_entry('b1', currentPage: 10)]);
      await state.startReadingSession('b1');
      await state.endReadingSession();
      await state.startReadingSession('b1');
      await state.endReadingSession();

      final stored = await sessions.recentSessions();
      expect(stored, hasLength(2));
      expect(stored[0].id, isNot(stored[1].id));
    });
  });

  group('finishing a book during a session', () {
    test('closes the session once, with no duplicate history', () async {
      await build([_entry('b1', currentPage: 300)]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 25));

      expect(await state.finish('b1'), isTrue);

      expect(state.bookById('b1')!.status, ReadingStatus.finished);
      expect(state.activeSession, isNull);
      final stored = await sessions.recentSessions();
      expect(stored, hasLength(1));
      expect(stored.single.bookId, 'b1');
      expect(stored.single.endPage, 300);
      expect(stored.single.duration, const Duration(minutes: 25));
    });

    test(
      'records the pages genuinely read when the page count is unknown',
      () async {
        // Finishing an unknown-length book snaps progress to 0, so the session
        // must use the page reached before the transition.
        await build([_entry('b1', totalPages: null, currentPage: 207)]);
        await state.startReadingSession('b1');
        clock.advance(const Duration(minutes: 30));

        expect(await state.finish('b1'), isTrue);

        final stored = (await sessions.recentSessions()).single;
        expect(stored.startPage, 207);
        expect(stored.endPage, 207);
        expect(stored.pagesRead, 0);
        expect(state.bookById('b1')!.totalPages, isNull);
      },
    );

    test('leaves a session on a different book alone', () async {
      await build([_entry('b1'), _entry('b2', currentPage: 50)]);
      await state.startReadingSession('b2');

      await state.finish('b1');

      expect(state.bookById('b1')!.status, ReadingStatus.finished);
      expect(state.activeSession!.bookId, 'b2');
      expect(await sessions.recentSessions(), isEmpty);
    });

    test('a rejected finish leaves the open session alone', () async {
      await build([
        _entry('b1'),
        _entry('b2', status: ReadingStatus.wantToRead),
      ]);
      await state.startReadingSession('b1');

      // b2 is not being read, so this is an expected rejection...
      expect(await state.finish('b2'), isFalse);
      expect(state.bookById('b2')!.status, ReadingStatus.wantToRead);
      // ...and the session the reader is actually in survives untouched.
      expect(state.activeSession, isNotNull);
      expect(state.activeSession!.bookId, 'b1');
      expect(await sessions.recentSessions(), isEmpty);
    });

    test('finishing with no session open records nothing extra', () async {
      await build([_entry('b1', currentPage: 100)]);
      expect(await state.finish('b1'), isTrue);
      expect(state.bookById('b1')!.currentPage, 320);
      expect(await sessions.recentSessions(), isEmpty);
    });
  });

  group('other transitions keep the session ledger honest', () {
    test('moveToWantToRead closes an open session first', () async {
      await build([_entry('b1', currentPage: 80)]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 15));

      expect(await state.moveToWantToRead('b1'), isTrue);

      expect(state.activeSession, isNull);
      final stored = (await sessions.recentSessions()).single;
      expect(stored.startPage, 80);
      expect(stored.endPage, 80);
      expect(state.bookById('b1')!.currentPage, 0);
    });

    test(
      'removing a book drops the open session without recording it',
      () async {
        await build([_entry('b1')]);
        await state.startReadingSession('b1');

        expect(await state.removeBook('b1'), isTrue);

        expect(state.activeSession, isNull);
        expect(await sessions.recentSessions(), isEmpty);
        // The reader is not stuck: another book can now start a session.
        expect(state.bookById('b1'), isNull);
      },
    );

    test('removing a different book leaves the session alone', () async {
      await build([_entry('b1'), _entry('b2')]);
      await state.startReadingSession('b1');
      await state.removeBook('b2');
      expect(state.activeSession!.bookId, 'b1');
    });
  });

  group('history queries', () {
    test('is empty when nothing has been recorded', () async {
      await build([_entry('b1')]);
      expect(await state.bookHistory('b1'), isEmpty);
      expect(await state.recentHistory(), isEmpty);
      expect(
        await state.historyInRange(
          clock.now.subtract(const Duration(days: 1)),
          clock.now.add(const Duration(days: 1)),
        ),
        isEmpty,
      );
    });

    test('returns sessions for one book, newest first', () async {
      await build([
        _entry('b1', currentPage: 100),
        _entry('b2', currentPage: 10),
      ]);

      // b1: 100 -> 200, then 200 -> 300. b2: 10 -> 60.
      await recordSession('b1', page: 200, minutes: 20);
      await recordSession('b2', page: 60, minutes: 5);
      await recordSession('b1', page: 300, minutes: 30);

      final b1 = await state.bookHistory('b1');
      expect(b1.map((s) => (s.startPage, s.endPage, s.pagesRead)), [
        (200, 300, 100),
        (100, 200, 100),
      ]);
      final b2 = await state.bookHistory('b2');
      expect(b2.map((s) => (s.startPage, s.endPage)), [(10, 60)]);
      expect(await state.bookHistory('unknown'), isEmpty);
    });

    test('recent history spans books, newest first', () async {
      await build([
        _entry('b1', currentPage: 100),
        _entry('b2', currentPage: 50),
      ]);
      await recordSession('b1', page: 150, minutes: 10);
      await recordSession('b2', page: 80, minutes: 20);
      await recordSession('b1', page: 175, minutes: 30);

      // Newest session first, regardless of which book it belongs to.
      final recent = await state.recentHistory();
      expect(recent.map((s) => (s.bookId, s.endPage)), [
        ('b1', 175),
        ('b2', 80),
        ('b1', 150),
      ]);
      expect((await state.recentHistory(limit: 2)).map((s) => s.endPage), [
        175,
        80,
      ]);
    });

    test('date range filters by start instant, inclusive', () async {
      await build([_entry('b1', currentPage: 1)]);
      await recordSession('b1', page: 2, minutes: 10);
      await recordSession('b1', page: 4, minutes: 60);
      await recordSession('b1', page: 8, minutes: 120);

      final all = await state.recentHistory();
      final middle = all[1]; // the second session chronologically

      // Bounds taken from that session's own start instant, so the assertion
      // does not depend on how the clock was stepped between records.
      final from = middle.startedAt.subtract(const Duration(seconds: 1));
      final to = middle.startedAt.add(const Duration(seconds: 1));
      final windowed = await state.historyInRange(from, to);
      expect(windowed.map((s) => s.endPage), [4]);
      expect(windowed.single.duration, const Duration(minutes: 60));

      // A window before all of them, and one after all of them, are empty.
      final first = all.last;
      expect(
        await state.historyInRange(
          first.startedAt.subtract(const Duration(days: 2)),
          first.startedAt.subtract(const Duration(days: 1)),
        ),
        isEmpty,
      );
      expect(
        await state.historyInRange(
          all.first.startedAt.add(const Duration(days: 1)),
          all.first.startedAt.add(const Duration(days: 2)),
        ),
        isEmpty,
      );
    });

    test('history is not affected by where the book is now', () async {
      await build([_entry('b1', currentPage: 100)]);
      await state.startReadingSession('b1');
      clock.advance(const Duration(minutes: 41));
      await state.updatePage('b1', 125);
      await state.endReadingSession();

      // The reader carries on long after the session ended.
      await state.updatePage('b1', 300);

      final stored = (await state.bookHistory('b1')).single;
      expect(stored.startPage, 100);
      expect(stored.endPage, 125);
      expect(stored.pagesRead, 25);
      expect(stored.duration, const Duration(minutes: 41));
    });
  });

  group('a backend with no session storage', () {
    Future<void> buildWithoutSessions() async {
      clock = _Clock(DateTime.utc(2026, 10, 7, 22, 32));
      state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        nowFn: clock.call,
      );
      await state.init();
    }

    test('reports that sessions are unsupported', () async {
      await buildWithoutSessions();
      expect(state.sessionsSupported, isFalse);
    });

    test('starting fails cleanly instead of throwing', () async {
      await buildWithoutSessions();
      expect(await state.startReadingSession('b1'), isFalse);
      expect(state.activeSession, isNull);
      // Asserted on the reader-facing surface, not on `lastError`: an
      // unsupported backend is an *expected* rejection, so it is recorded as a
      // typed validation error rather than a raw failure. What matters is that
      // the reader is told, and told in plain language.
      expect(state.lastValidationError, ShelfValidationError.unsupported);
      expect(state.lastFailureMessage, isNotNull);
      expect(state.lastFailureMessage, isNot(contains('sqlite')));
    });

    test('history queries return empty rather than failing', () async {
      await buildWithoutSessions();
      expect(await state.bookHistory('b1'), isEmpty);
      expect(await state.recentHistory(), isEmpty);
      expect(
        await state.historyInRange(
          clock.now.subtract(const Duration(days: 1)),
          clock.now,
        ),
        isEmpty,
      );
    });

    test('existing reading features still work', () async {
      await buildWithoutSessions();
      expect(await state.updatePage('b1', 42), isTrue);
      expect(state.bookById('b1')!.currentPage, 42);
      expect(await state.finish('b1'), isTrue);
    });
  });

  group('active session value object', () {
    test('pagesReadSoFar never goes negative', () {
      final active = ActiveReadingSession(
        bookId: 'b1',
        startedAt: DateTime.utc(2026, 10, 7),
        startPage: 100,
      );
      expect(active.pagesReadSoFar(150), 50);
      expect(active.pagesReadSoFar(100), 0);
      expect(active.pagesReadSoFar(20), 0);
    });

    test('elapsed never goes negative', () {
      final startedAt = DateTime.utc(2026, 10, 7, 12);
      final active = ActiveReadingSession(
        bookId: 'b1',
        startedAt: startedAt,
        startPage: 0,
      );
      expect(
        active.elapsed(startedAt.add(const Duration(minutes: 5))),
        const Duration(minutes: 5),
      );
      expect(
        active.elapsed(startedAt.subtract(const Duration(minutes: 5))),
        Duration.zero,
      );
    });
  });
}
