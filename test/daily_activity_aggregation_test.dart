import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_reading_session_repository.dart';
import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/domain/models/reading_session.dart';

import 'helpers/sqlite3_test_bootstrap.dart';

/// How daily activity is derived from persisted sessions.
///
/// The rules these tests pin down:
///
/// * a day is active when at least one session **started** on that local day;
/// * duration comes from the session's own two instants;
/// * pages come from the session's own page range, never negative;
/// * days are the reader's **local** calendar days, not UTC days;
/// * a session that crosses midnight is attributed in full to the day it
///   started, so no time is double-counted and no session is invented;
/// * the only source is the `reading_sessions` table, so page *progress* is
///   never added on top of session pages.
void main() {
  setUpAll(ensureSqliteForTests);

  late Database db;
  late LocalReadingSessionRepository repo;

  setUp(() {
    db = openInMemoryShelfDatabase();
    repo = LocalReadingSessionRepository(db);
    // Sessions reference a book, so the catalogue needs one.
    for (final id in ['b1', 'b2']) {
      db.execute(
        'INSERT INTO books (id, title, author, cover_url, genres) '
        "VALUES (?, ?, ?, '', '[]')",
        [id, 'Book $id', 'Author $id'],
      );
    }
  });

  tearDown(() => db.dispose());

  Future<void> add(
    String id,
    DateTime start,
    Duration length, {
    int startPage = 0,
    int endPage = 10,
    String bookId = 'b1',
  }) async {
    await repo.addSession(
      ReadingSession(
        id: id,
        bookId: bookId,
        startedAt: start.toUtc(),
        endedAt: start.add(length).toUtc(),
        startPage: startPage,
        endPage: endPage,
      ),
    );
  }

  DailyReadingActivity? day(List<DailyReadingActivity> all, DateTime d) {
    for (final entry in all) {
      if (entry.key == localDayKey(d)) return entry;
    }
    return null;
  }

  group('empty history', () {
    test('reports no activity at all', () async {
      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );
      expect(all, isEmpty);
    });

    test('a month with no sessions yields no days', () async {
      await add('s1', DateTime(2026, 9, 12, 10), const Duration(hours: 1));
      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );
      expect(all, isEmpty, reason: 'October has no sessions at all');
    });
  });

  group('a single active day', () {
    test('reports the session count, duration and pages', () async {
      await add(
        's1',
        DateTime(2026, 10, 8, 19),
        const Duration(minutes: 45),
        startPage: 10,
        endPage: 55,
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all, hasLength(1));
      final d = day(all, DateTime(2026, 10, 8))!;
      expect(d.sessionCount, 1);
      expect(d.readingDuration, const Duration(minutes: 45));
      expect(d.pagesRead, 45);
      expect(d.isEmpty, isFalse);
    });
  });

  group('several sessions on the same date', () {
    test('are summed into one day', () async {
      await add(
        's1',
        DateTime(2026, 10, 8, 9),
        const Duration(minutes: 30),
        startPage: 0,
        endPage: 20,
      );
      await add(
        's2',
        DateTime(2026, 10, 8, 14),
        const Duration(minutes: 20),
        startPage: 20,
        endPage: 35,
      );
      await add(
        's3',
        DateTime(2026, 10, 8, 21),
        const Duration(minutes: 10),
        startPage: 35,
        endPage: 40,
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all, hasLength(1), reason: 'three sessions, one local day');
      final d = day(all, DateTime(2026, 10, 8))!;
      expect(d.sessionCount, 3);
      expect(d.readingDuration, const Duration(minutes: 60));
      expect(d.pagesRead, 40);
    });
  });

  group('sessions on different dates', () {
    test('land on separate days', () async {
      await add('s1', DateTime(2026, 10, 8, 9), const Duration(minutes: 30));
      await add('s2', DateTime(2026, 10, 9, 9), const Duration(minutes: 30));
      await add('s3', DateTime(2026, 10, 11, 9), const Duration(minutes: 30));

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all, hasLength(3));
      expect(day(all, DateTime(2026, 10, 8))!.sessionCount, 1);
      expect(day(all, DateTime(2026, 10, 9))!.sessionCount, 1);
      expect(day(all, DateTime(2026, 10, 11))!.sessionCount, 1);
    });
  });

  group('page values', () {
    test('a backwards page range cannot be recorded at all', () {
      // Reading back through a book: end < start. The domain model refuses the
      // session outright, so the impossible record can never reach storage.
      expect(
        () => ReadingSession(
          id: 'bad',
          bookId: 'b1',
          startedAt: DateTime.utc(2026, 10, 8, 9),
          endedAt: DateTime.utc(2026, 10, 8, 9, 20),
          startPage: 50,
          endPage: 30,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test(
      'a raw row with a backwards range still counts as zero pages',
      () async {
        // Second line of defence. The model prevents such a row, but a row
        // written by an older build or another writer could still be in the
        // table, and the aggregation must not turn it into a negative number
        // that subtracts from the month's total.
        db.execute(
          'INSERT INTO reading_sessions '
          '(id, book_id, started_at, ended_at, start_page, end_page) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [
            'raw',
            'b1',
            DateTime.utc(2026, 10, 8, 9).toIso8601String(),
            DateTime.utc(2026, 10, 8, 9, 20).toIso8601String(),
            50,
            30,
          ],
        );

        final all = await repo.dailyActivity(
          from: DateTime(2026, 10, 1),
          to: DateTime(2026, 10, 31),
        );

        expect(day(all, DateTime(2026, 10, 8))!.pagesRead, 0);
      },
    );

    test('the same page range on two days counts once per day', () async {
      // The same pages read on two different days is two days of reading, not
      // one: the sessions are the record of what happened, and each session
      // contributes its own range.
      await add(
        's1',
        DateTime(2026, 10, 8, 9),
        const Duration(minutes: 20),
        startPage: 0,
        endPage: 40,
      );
      await add(
        's2',
        DateTime(2026, 10, 9, 9),
        const Duration(minutes: 20),
        startPage: 0,
        endPage: 40,
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(day(all, DateTime(2026, 10, 8))!.pagesRead, 40);
      expect(day(all, DateTime(2026, 10, 9))!.pagesRead, 40);
    });
  });

  group('no double counting', () {
    test('pages come from the session, not from page progress', () async {
      // The shelf's `current_page` is a reader's current position, not a
      // history of reading. Adding it to the session pages would count the
      // same pages twice, so the aggregation must not see it at all.
      db.execute(
        "INSERT INTO shelf_entries (book_id, status, current_page) "
        "VALUES ('b1', 'reading', 500)",
      );
      await add(
        's1',
        DateTime(2026, 10, 8, 9),
        const Duration(minutes: 20),
        startPage: 0,
        endPage: 40,
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(
        day(all, DateTime(2026, 10, 8))!.pagesRead,
        40,
        reason: 'the 500-page progress must not be added to the 40 pages read',
      );
    });

    test(
      'editing a session replaces its figures rather than adding to them',
      () async {
        await add(
          's1',
          DateTime(2026, 10, 8, 9),
          const Duration(minutes: 30),
          startPage: 0,
          endPage: 30,
        );
        await repo.updateSession(
          ReadingSession(
            id: 's1',
            bookId: 'b1',
            startedAt: DateTime(2026, 10, 8, 9).toUtc(),
            endedAt: DateTime(2026, 10, 8, 9, 45).toUtc(),
            startPage: 0,
            endPage: 45,
          ),
        );

        final all = await repo.dailyActivity(
          from: DateTime(2026, 10, 1),
          to: DateTime(2026, 10, 31),
        );

        final d = day(all, DateTime(2026, 10, 8))!;
        expect(d.sessionCount, 1);
        expect(d.pagesRead, 45);
        expect(d.readingDuration, const Duration(minutes: 45));
      },
    );

    test('deleting a session removes its contribution', () async {
      await add(
        's1',
        DateTime(2026, 10, 8, 9),
        const Duration(minutes: 30),
        startPage: 0,
        endPage: 30,
      );
      expect(await repo.deleteSession('s1'), isTrue);

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );
      expect(all, isEmpty);
    });
  });

  group('local dates, not UTC dates', () {
    test('a late-evening local session stays on its own local day', () async {
      // 23:40 local. Grouping by the raw UTC date would push this onto the
      // next day for any reader east of UTC.
      await add(
        's1',
        DateTime(2026, 10, 8, 23, 40),
        const Duration(minutes: 15),
        startPage: 0,
        endPage: 5,
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all, hasLength(1));
      expect(all.single.date, DateTime(2026, 10, 8));
      expect(day(all, DateTime(2026, 10, 9)), isNull);
    });

    test('an early-morning local session stays on its own local day', () async {
      await add(
        's1',
        DateTime(2026, 10, 9, 0, 20),
        const Duration(minutes: 15),
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all.single.date, DateTime(2026, 10, 9));
    });
  });

  group('a session that crosses midnight', () {
    test('is attributed in full to the day it started', () async {
      // 23:30 to 00:20. Splitting it would either double-count its time or
      // invent a session that was never recorded; the rule is that the whole
      // session lands on its start day.
      await add(
        's1',
        DateTime(2026, 10, 8, 23, 30),
        const Duration(minutes: 50),
        startPage: 0,
        endPage: 10,
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all, hasLength(1));
      final d = all.single;
      expect(d.date, DateTime(2026, 10, 8));
      expect(
        d.readingDuration,
        const Duration(minutes: 50),
        reason: 'the whole session counts, once, on the day it started',
      );
      expect(
        day(all, DateTime(2026, 10, 9)),
        isNull,
        reason: 'the day it ended on is untouched by it',
      );
    });
  });

  group('month boundaries', () {
    test('the last day of a month belongs to that month', () async {
      await add('s1', DateTime(2026, 9, 30, 22), const Duration(minutes: 30));

      final september = await repo.dailyActivity(
        from: DateTime(2026, 9, 1),
        to: DateTime(2026, 9, 30),
      );
      final october = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(september, hasLength(1));
      expect(september.single.date, DateTime(2026, 9, 30));
      expect(october, isEmpty);
    });

    test('the first day of a month belongs to that month', () async {
      await add('s1', DateTime(2026, 10, 1, 0, 5), const Duration(minutes: 30));

      final october = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );
      final september = await repo.dailyActivity(
        from: DateTime(2026, 9, 1),
        to: DateTime(2026, 9, 30),
      );

      expect(october, hasLength(1));
      expect(october.single.date, DateTime(2026, 10, 1));
      expect(september, isEmpty);
    });

    test('the final day of the range is included in full', () async {
      await add('s1', DateTime(2026, 10, 31, 23), const Duration(minutes: 50));

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(all, hasLength(1));
      expect(
        all.single.readingDuration,
        const Duration(minutes: 50),
        reason:
            'a session running past midnight must not lose its last minutes '
            'to the end of the range',
      );
    });
  });

  group('derived figures', () {
    test('a day reports the distinct books read on it', () async {
      await add(
        's1',
        DateTime(2026, 10, 8, 9),
        const Duration(minutes: 20),
        bookId: 'b1',
      );
      await add(
        's2',
        DateTime(2026, 10, 8, 11),
        const Duration(minutes: 20),
        bookId: 'b2',
      );
      await add(
        's3',
        DateTime(2026, 10, 8, 13),
        const Duration(minutes: 20),
        bookId: 'b1',
      );

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      final d = day(all, DateTime(2026, 10, 8))!;
      expect(d.sessionCount, 3);
      expect(d.bookIds, ['b1', 'b2']);
    });

    test('a sub-minute session still counts as reading time', () async {
      await add('s1', DateTime(2026, 10, 8, 9), const Duration(seconds: 20));

      final all = await repo.dailyActivity(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 31),
      );

      expect(
        day(all, DateTime(2026, 10, 8))!.readingDuration,
        const Duration(seconds: 20),
      );
    });

    test('a zero-length session cannot be recorded either', () {
      // The model requires the end to be strictly after the start, so a
      // session with no duration cannot exist.
      expect(
        () => ReadingSession(
          id: 'bad',
          bookId: 'b1',
          startedAt: DateTime.utc(2026, 10, 8, 9),
          endedAt: DateTime.utc(2026, 10, 8, 9),
          startPage: 0,
          endPage: 10,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
