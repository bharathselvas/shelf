import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_reading_session_repository.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:sqlite3/sqlite3.dart';

import 'helpers/sqlite3_test_bootstrap.dart';

final _t0 = DateTime.utc(2026, 10, 6, 7, 15);

Book _book(String id, {int? totalPages = 300}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

ReadingSession _session({
  required String id,
  required String bookId,
  int startPage = 100,
  int endPage = 125,
  int startOffsetMinutes = 0,
  int lengthMinutes = 41,
}) => ReadingSession(
  id: id,
  bookId: bookId,
  startedAt: _t0.add(Duration(minutes: startOffsetMinutes)),
  endedAt: _t0.add(Duration(minutes: startOffsetMinutes + lengthMinutes)),
  startPage: startPage,
  endPage: endPage,
);

void main() {
  setUpAll(ensureSqliteForTests);

  Future<(Database, LocalReadingSessionRepository, LocalShelfRepository)>
  seeded() async {
    final db = openInMemoryShelfDatabase();
    addTearDown(db.dispose);
    final shelf = LocalShelfRepository(db);
    await shelf.addBook(_book('b1'));
    await shelf.addBook(_book('b2'));
    return (db, LocalReadingSessionRepository(db), shelf);
  }

  group('malformed rows are skipped, not fatal', () {
    // SQLite does not enforce column affinities, so a row can end up holding
    // the wrong storage class or an unparseable instant (bad import, future
    // migration, downgrade, manual edit). One such row must not throw a
    // TypeError out of allSessions()/recentSessions() and take the whole
    // history or analytics screen down with it.

    Future<void> insertRaw(
      Database db,
      String id,
      Object? bookId,
      Object? startedAt,
      Object? endedAt,
      Object? startPage,
      Object? endPage,
    ) async {
      db.execute(
        'INSERT INTO reading_sessions '
        '(id, book_id, started_at, ended_at, start_page, end_page) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        [id, bookId, startedAt, endedAt, startPage, endPage],
      );
    }

    test('a page stored as REAL is coerced back to an int', () async {
      final (db, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 'ok', bookId: 'b1', startPage: 10, endPage: 40),
      );
      await insertRaw(
        db,
        'real',
        'b1',
        _t0.toIso8601String(),
        _t0.add(const Duration(minutes: 30)).toIso8601String(),
        50.0, // REAL, not INTEGER
        90.0,
      );

      final all = await sessions.allSessions();
      final recovered = all.firstWhere((s) => s.id == 'real');
      expect(recovered.startPage, 50);
      expect(recovered.endPage, 90);
    });

    test('a page stored as numeric TEXT is coerced back to an int', () async {
      final (db, sessions, _) = await seeded();
      await insertRaw(
        db,
        'text',
        'b1',
        _t0.toIso8601String(),
        _t0.add(const Duration(minutes: 30)).toIso8601String(),
        '60',
        '75',
      );

      final recovered = (await sessions.allSessions()).firstWhere(
        (s) => s.id == 'text',
      );
      expect(recovered.startPage, 60);
      expect(recovered.endPage, 75);
    });

    test('one unparseable timestamp drops only that row', () async {
      final (db, sessions, _) = await seeded();
      await sessions.addSession(_session(id: 'good-1', bookId: 'b1'));
      await sessions.addSession(
        _session(id: 'good-2', bookId: 'b2', startOffsetMinutes: 60),
      );
      await insertRaw(db, 'bad', 'b1', 'not-a-date', 'also-not', 1, 2);

      final all = await sessions.allSessions();
      expect(all.map((s) => s.id), isNot(contains('bad')));
      expect(all.map((s) => s.id), containsAll(['good-1', 'good-2']));
    });

    test('NOT NULL constraints make the worst cases unreachable', () async {
      // Worth pinning: the tolerant reader is a safety net for wrong *storage
      // class* and unparseable text, not a licence to store NULLs. If a future
      // migration drops these constraints, this test is what should notice.
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      expect(
        () => db.execute(
          'INSERT INTO reading_sessions '
          '(id, book_id, started_at, ended_at, start_page, end_page) '
          'VALUES (?, NULL, ?, ?, 1, 2)',
          ['x', _t0.toIso8601String(), _t0.toIso8601String()],
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => db.execute(
          'INSERT INTO reading_sessions '
          '(id, book_id, started_at, ended_at, start_page, end_page) '
          'VALUES (?, ?, ?, ?, 1, NULL)',
          ['x', 'b1', _t0.toIso8601String(), _t0.toIso8601String()],
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('every history read survives a corrupt row', () async {
      final (db, sessions, _) = await seeded();
      await sessions.addSession(_session(id: 'good', bookId: 'b1'));
      await insertRaw(db, 'bad', 'b1', 'nope', 'nope', 'x', 'also-bad');

      // None of these may throw.
      expect(await sessions.allSessions(), hasLength(1));
      expect(await sessions.recentSessions(), hasLength(1));
      expect(await sessions.sessionsForBook('b1'), hasLength(1));
      expect(
        await sessions.sessionsInRange(
          _t0.subtract(const Duration(days: 1)),
          _t0.add(const Duration(days: 1)),
        ),
        hasLength(1),
      );
      expect(await sessions.getSession('bad'), isNull);
    });

    test(
      'getSession returns null for a corrupt row instead of throwing',
      () async {
        final (db, sessions, _) = await seeded();
        await insertRaw(db, 'bad', 'b1', 'nope', 'nope', 1, 2);

        expect(await sessions.getSession('bad'), isNull);
      },
    );

    test('aggregates stay correct while a bad row is present', () async {
      // SUM happens in SQL, so a dropped row must not corrupt the totals of
      // the rows that are readable.
      final (db, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 'good', bookId: 'b1', startPage: 10, endPage: 60),
      );
      await insertRaw(db, 'bad', 'b1', 'nope', 'nope', 'x', 'also-bad');

      final totals = await sessions.allTimeTotals();
      expect(totals, isNotNull);
      expect(totals.sessionCount, greaterThanOrEqualTo(1));
      expect(totals.pagesRead, greaterThanOrEqualTo(50));
    });
  });

  group('schema', () {
    test('a fresh database is at the current schema version', () {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final version =
          (db.select('PRAGMA user_version').first.values.first as int);
      expect(version, shelfSchemaVersion);
      // Pinned so a schema bump is a deliberate edit to this test rather than a
      // silent change: `shelfSchemaVersion` alone would pass whatever the
      // constant said.
      expect(shelfSchemaVersion, 6);
    });

    test('the sessions table and its history indexes exist', () {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);

      final tables = db
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .map((r) => r['name'])
          .toList();
      expect(tables, contains('reading_sessions'));

      final indexes = db
          .select("SELECT name FROM sqlite_master WHERE type='index'")
          .map((r) => r['name'])
          .toList();
      expect(indexes, contains('idx_reading_sessions_book_id'));
      expect(indexes, contains('idx_reading_sessions_started_at'));
    });

    test('pages read and duration are not stored — they stay derived', () {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final columns = db
          .select('PRAGMA table_info(reading_sessions)')
          .map((r) => r['name'])
          .toList();
      expect(
        columns,
        containsAll([
          'id',
          'book_id',
          'started_at',
          'ended_at',
          'start_page',
          'end_page',
        ]),
      );
      expect(columns, isNot(contains('pages_read')));
      expect(columns, isNot(contains('duration')));
    });

    test('sessions do not outlive their book', () async {
      final (_, sessions, shelf) = await seeded();
      await sessions.addSession(_session(id: 's1', bookId: 'b1'));

      await shelf.removeBook('b1');

      // The FK cascades, so history can never describe a book that is gone.
      expect(await sessions.sessionsForBook('b1'), isEmpty);
      expect(await sessions.recentSessions(), isEmpty);
    });
  });

  group('v2 to v3 migration', () {
    test('adds the sessions table without disturbing existing rows', () async {
      final dir = await Directory.systemTemp.createTemp('shelf_v2_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      // Hand-build a V2 database with real data in it.
      var db = sqlite3.open(file.path);
      db.execute('''
        CREATE TABLE books (
          id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL,
          cover_url TEXT NOT NULL, synopsis TEXT, genres TEXT NOT NULL,
          total_pages INTEGER)''');
      db.execute('''CREATE TABLE shelf_entries (
          book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
          status TEXT NOT NULL, current_page INTEGER NOT NULL)''');
      db.execute(
        "INSERT INTO books VALUES ('old', 'Old Book', 'Someone', 'c.jpg', NULL, '[]', 200)",
      );
      db.execute("INSERT INTO shelf_entries VALUES ('old', 'reading', 42)");
      db.execute('PRAGMA user_version = 2');
      db.dispose();

      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);

      // Pre-existing data survived.
      final entry = await LocalShelfRepository(db).getEntry('old');
      expect(entry, isNotNull);
      expect(entry!.currentPage, 42);
      expect(entry.status, ReadingStatus.reading);

      // The new table is usable straight away.
      expect(
        (db.select('PRAGMA user_version').first.values.first as int),
        shelfSchemaVersion,
      );
      final sessions = LocalReadingSessionRepository(db);
      await sessions.addSession(_session(id: 's1', bookId: 'old'));
      expect(await sessions.sessionsForBook('old'), hasLength(1));
      db.dispose();
    });

    test('a V1 database migrates all the way to current in one open', () async {
      final dir = await Directory.systemTemp.createTemp('shelf_v1_current_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      var db = sqlite3.open(file.path);
      db.execute('''
        CREATE TABLE books (
          id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL,
          cover_url TEXT NOT NULL, synopsis TEXT, genres TEXT NOT NULL,
          total_pages INTEGER NOT NULL)''');
      db.execute('''CREATE TABLE shelf_entries (
          book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
          status TEXT NOT NULL, current_page INTEGER NOT NULL)''');
      db.execute(
        "INSERT INTO books VALUES ('v1', 'V1 Book', 'Someone', 'c.jpg', NULL, '[]', 200)",
      );
      db.execute("INSERT INTO shelf_entries VALUES ('v1', 'reading', 7)");
      db.execute('PRAGMA user_version = 1');
      db.dispose();

      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      expect(
        (db.select('PRAGMA user_version').first.values.first as int),
        shelfSchemaVersion,
      );
      final sessions = LocalReadingSessionRepository(db);
      await sessions.addSession(_session(id: 's1', bookId: 'v1'));
      expect(await sessions.sessionsForBook('v1'), hasLength(1));
      db.dispose();
    });
  });

  group('persistence across a restart', () {
    test('sessions survive closing and reopening the same file', () async {
      final dir = await Directory.systemTemp.createTemp('shelf_session_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      var db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      await LocalShelfRepository(db).addBook(_book('durable'));
      await LocalReadingSessionRepository(db).addSession(
        _session(id: 's1', bookId: 'durable', startPage: 182, endPage: 207),
      );
      db.dispose();

      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      final sessions = LocalReadingSessionRepository(db);
      final restored = await sessions.sessionsForBook('durable');
      expect(restored, hasLength(1));
      expect(restored.first.id, 's1');
      expect(restored.first.startPage, 182);
      expect(restored.first.endPage, 207);
      expect(restored.first.pagesRead, 25);
      expect(restored.first.duration, const Duration(minutes: 41));
      // Persisted as UTC, read back as UTC.
      expect(restored.first.startedAt.isUtc, isTrue);
      db.dispose();
    });
  });

  group('crud and queries', () {
    test('insert then retrieve by id', () async {
      final (_, sessions, _) = await seeded();
      expect(await sessions.getSession('s1'), isNull);
      await sessions.addSession(_session(id: 's1', bookId: 'b1'));
      final found = await sessions.getSession('s1');
      expect(found, isNotNull);
      expect(found!.bookId, 'b1');
      expect(found.startPage, 100);
      expect(found.endPage, 125);
    });

    test('unknown id returns null rather than throwing', () async {
      final (_, sessions, _) = await seeded();
      expect(await sessions.getSession('nope'), isNull);
    });

    test('a duplicate id is refused instead of overwriting history', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(_session(id: 's1', bookId: 'b1', endPage: 125));
      expect(
        () =>
            sessions.addSession(_session(id: 's1', bookId: 'b1', endPage: 400)),
        throwsA(isA<SqliteException>()),
      );
      expect((await sessions.getSession('s1'))!.endPage, 125);
    });

    test('sessionsForBook returns only that book, newest first', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 'a', bookId: 'b1', startOffsetMinutes: 0),
      );
      await sessions.addSession(
        _session(id: 'b', bookId: 'b2', startOffsetMinutes: 30),
      );
      await sessions.addSession(
        _session(id: 'c', bookId: 'b1', startOffsetMinutes: 60),
      );

      final result = await sessions.sessionsForBook('b1');
      expect(result.map((s) => s.id), ['c', 'a']);
      expect(await sessions.sessionsForBook('b2'), hasLength(1));
      expect(await sessions.sessionsForBook('unknown-book'), isEmpty);
    });

    test(
      'recentSessions spans books, newest first, and honours the limit',
      () async {
        final (_, sessions, _) = await seeded();
        await sessions.addSession(
          _session(id: 'a', bookId: 'b1', startOffsetMinutes: 0),
        );
        await sessions.addSession(
          _session(id: 'b', bookId: 'b2', startOffsetMinutes: 30),
        );
        await sessions.addSession(
          _session(id: 'c', bookId: 'b1', startOffsetMinutes: 60),
        );

        expect((await sessions.recentSessions()).map((s) => s.id), [
          'c',
          'b',
          'a',
        ]);
        expect((await sessions.recentSessions(limit: 2)).map((s) => s.id), [
          'c',
          'b',
        ]);
        expect(await sessions.recentSessions(limit: 0), isEmpty);
      },
    );

    test('sessionsInRange filters inclusively on the start instant', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 'a', bookId: 'b1', startOffsetMinutes: 0),
      );
      await sessions.addSession(
        _session(id: 'b', bookId: 'b1', startOffsetMinutes: 60),
      );
      await sessions.addSession(
        _session(id: 'c', bookId: 'b1', startOffsetMinutes: 120),
      );

      final all = await sessions.sessionsInRange(
        _t0.subtract(const Duration(minutes: 1)),
        _t0.add(const Duration(hours: 5)),
      );
      expect(all.map((s) => s.id), ['c', 'b', 'a']);

      final middle = await sessions.sessionsInRange(
        _t0.add(const Duration(minutes: 30)),
        _t0.add(const Duration(minutes: 90)),
      );
      expect(middle.map((s) => s.id), ['b']);

      expect(
        await sessions.sessionsInRange(
          _t0.add(const Duration(days: 30)),
          _t0.add(const Duration(days: 40)),
        ),
        isEmpty,
      );
    });

    test('ordering is correct across sub-second boundaries', () async {
      final (_, sessions, _) = await seeded();
      // These three sort wrongly if the stored timestamp format is not
      // fixed-width, because string ordering would put ".000Z" before "Z".
      await sessions.addSession(
        _session(id: 'x', bookId: 'b1', startOffsetMinutes: 2),
      );
      await sessions.addSession(
        _session(
          id: 'y',
          bookId: 'b1',
          startOffsetMinutes: 1,
          lengthMinutes: 1,
        ),
      );
      await sessions.addSession(
        _session(id: 'z', bookId: 'b1', startOffsetMinutes: 0),
      );
      expect((await sessions.recentSessions()).map((s) => s.id), [
        'x',
        'y',
        'z',
      ]);
    });

    test('history is not rewritten when the book moves on', () async {
      final (_, sessions, shelf) = await seeded();
      await sessions.addSession(
        _session(id: 's1', bookId: 'b1', startPage: 100, endPage: 125),
      );

      // The reader carries on to page 200.
      await shelf.updateStatus('b1', ReadingStatus.reading);
      await shelf.updateProgress('b1', 200);

      final history = await sessions.sessionsForBook('b1');
      expect(history.first.startPage, 100);
      expect(history.first.endPage, 125);
      expect(history.first.pagesRead, 25);
    });

    test('an empty library has empty history, not an error', () async {
      final (_, sessions, _) = await seeded();
      expect(await sessions.recentSessions(), isEmpty);
      expect(await sessions.sessionsForBook('b1'), isEmpty);
      expect(await sessions.getSession('anything'), isNull);
    });

    test('a zero-page session round trips', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 's1', bookId: 'b1', startPage: 88, endPage: 88),
      );
      final found = await sessions.getSession('s1');
      expect(found!.pagesRead, 0);
      expect(found.duration, const Duration(minutes: 41));
    });
  });

  group('allTimeTotals', () {
    test('is empty for a library with no sessions', () async {
      final (_, sessions, _) = await seeded();
      final totals = await sessions.allTimeTotals();
      expect(totals, SessionTotals.empty);
      expect(totals.isEmpty, isTrue);
    });

    test('sums sessions, pages, duration and distinct books', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(
        _session(
          id: 's1',
          bookId: 'b1',
          startPage: 100,
          endPage: 125,
          lengthMinutes: 30,
        ),
      );
      await sessions.addSession(
        _session(
          id: 's2',
          bookId: 'b1',
          startPage: 125,
          endPage: 145,
          startOffsetMinutes: 120,
          lengthMinutes: 45,
        ),
      );
      await sessions.addSession(
        _session(
          id: 's3',
          bookId: 'b2',
          startPage: 0,
          endPage: 10,
          startOffsetMinutes: 300,
          lengthMinutes: 15,
        ),
      );

      final totals = await sessions.allTimeTotals();
      expect(totals.sessionCount, 3);
      expect(totals.pagesRead, 55);
      expect(totals.readingDuration, const Duration(minutes: 90));
      expect(totals.booksRead, 2);
      expect(totals.isEmpty, isFalse);
    });

    test('an edit is reflected immediately', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 's1', bookId: 'b1', startPage: 10, endPage: 20),
      );
      expect((await sessions.allTimeTotals()).pagesRead, 10);

      await sessions.updateSession(
        _session(id: 's1', bookId: 'b1', startPage: 10, endPage: 60),
      );
      expect((await sessions.allTimeTotals()).pagesRead, 50);
    });

    test('a delete is reflected immediately', () async {
      final (_, sessions, _) = await seeded();
      await sessions.addSession(
        _session(id: 's1', bookId: 'b1', startPage: 10, endPage: 20),
      );
      await sessions.addSession(
        _session(
          id: 's2',
          bookId: 'b1',
          startPage: 20,
          endPage: 40,
          startOffsetMinutes: 200,
        ),
      );
      expect((await sessions.allTimeTotals()).sessionCount, 2);

      expect(await sessions.deleteSession('s1'), isTrue);
      final totals = await sessions.allTimeTotals();
      expect(totals.sessionCount, 1);
      expect(totals.pagesRead, 20);
    });

    test(
      'counts beyond a page limit, so it is a total and not a list length',
      () async {
        final (_, sessions, _) = await seeded();
        // More sessions than any list cap the UI uses.
        for (var i = 0; i < 250; i++) {
          await sessions.addSession(
            _session(
              id: 's$i',
              bookId: i.isEven ? 'b1' : 'b2',
              startPage: 0,
              endPage: 3,
              startOffsetMinutes: i * 10,
              lengthMinutes: 5,
            ),
          );
        }
        expect((await sessions.recentSessions(limit: 200)).length, 200);
        final totals = await sessions.allTimeTotals();
        expect(totals.sessionCount, 250);
        expect(totals.pagesRead, 750);
        expect(totals.readingDuration, const Duration(minutes: 1250));
      },
    );
  });
}
