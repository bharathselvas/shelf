import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:shelf/data/local/local_book_content_repositories.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_reading_goal_repository.dart';
import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/reading_goal.dart';
import 'package:shelf/domain/repositories/book_content_repositories.dart';
import 'package:shelf/domain/repositories/reading_goal_repository.dart';

import 'helpers/sqlite3_test_bootstrap.dart';

const _bookId = 'b1';

/// Inserts the parent book every per-book table references.
void _seedBook(Database db) {
  db.execute(
    "INSERT INTO books (id, title, author, cover_url, synopsis, genres, total_pages) "
    "VALUES ('$_bookId', 'T', 'A', '', NULL, '[]', 300)",
  );
}

final _created = DateTime.utc(2026, 10, 1, 12);

void main() {
  setUpAll(ensureSqliteForTests);

  group('schema', () {
    test(
      'a fresh database has every table and index at the current version',
      () {
        final db = openInMemoryShelfDatabase();
        addTearDown(db.dispose);

        final tables = db
            .select("SELECT name FROM sqlite_master WHERE type='table'")
            .map((r) => r['name'])
            .toSet();
        for (final table in [
          'books',
          'shelf_entries',
          'profiles',
          'settings',
          'reading_sessions',
          'reading_goals',
          'book_notes',
          'bookmarks',
          'book_quotes',
          'book_reviews',
        ]) {
          expect(tables, contains(table), reason: table);
        }

        final indexes = db
            .select("SELECT name FROM sqlite_master WHERE type='index'")
            .map((r) => r['name'])
            .toSet();
        for (final index in [
          'idx_reading_goals_slot',
          'idx_book_notes_book_id',
          'idx_bookmarks_book_id',
          'idx_book_quotes_book_id',
        ]) {
          expect(indexes, contains(index), reason: index);
        }

        expect(
          db.select('PRAGMA foreign_keys').first.values.first,
          1,
          reason: 'foreign keys must be enforced on every connection',
        );
      },
    );

    test('v3 -> v4 adds tables without touching existing rows', () {
      final dir = Directory.systemTemp.createTempSync('shelf_v3_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      var db = sqlite3.open(file.path);
      db.execute('''
        CREATE TABLE books (id TEXT PRIMARY KEY, title TEXT NOT NULL,
          author TEXT NOT NULL, cover_url TEXT NOT NULL, synopsis TEXT,
          genres TEXT NOT NULL, total_pages INTEGER)''');
      db.execute('''CREATE TABLE shelf_entries (book_id TEXT PRIMARY KEY
        REFERENCES books(id) ON DELETE CASCADE, status TEXT NOT NULL,
        current_page INTEGER NOT NULL)''');
      db.execute(
        '''CREATE TABLE profiles (id TEXT PRIMARY KEY, name TEXT NOT NULL,
        avatar_url TEXT NOT NULL, member_since TEXT NOT NULL)''',
      );
      db.execute(
        'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      db.execute('''CREATE TABLE reading_sessions (id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        started_at TEXT NOT NULL, ended_at TEXT NOT NULL, start_page INTEGER NOT NULL,
        end_page INTEGER NOT NULL)''');
      db.execute("INSERT INTO books VALUES ('b1','T','A','',NULL,'[]',300)");
      db.execute("INSERT INTO shelf_entries VALUES ('b1','reading',42)");
      db.execute(
        "INSERT INTO reading_sessions VALUES "
        "('s1','b1','2026-10-01T10:00:00.000Z','2026-10-01T11:00:00.000Z',10,25)",
      );
      db.execute('PRAGMA user_version = 3');
      db.dispose();

      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      expect(
        db.select('PRAGMA user_version').first.values.first,
        shelfSchemaVersion,
      );
      expect(
        db
            .select('SELECT current_page FROM shelf_entries')
            .single['current_page'],
        42,
      );
      expect(
        db.select('SELECT COUNT(*) c FROM reading_sessions').single['c'],
        1,
      );
      for (final table in [
        'reading_goals',
        'book_notes',
        'bookmarks',
        'book_quotes',
        'book_reviews',
      ]) {
        expect(
          db.select(
            "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
            [table],
          ),
          isNotEmpty,
          reason: table,
        );
      }
      db.dispose();
    });

    test('reopening a migrated file is idempotent', () async {
      final dir = Directory.systemTemp.createTempSync('shelf_reopen_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      var db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      _seedBook(db);
      await LocalBookNoteRepository(db).addNote(
        Note(id: 'n1', bookId: _bookId, text: 'kept', createdAt: _created),
      );
      db.dispose();

      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      expect(
        await LocalBookNoteRepository(db).notesForBook(_bookId),
        hasLength(1),
      );
      db.dispose();
    });
  });

  group('book notes', () {
    late Database db;
    late BookNoteRepository repo;

    setUp(() {
      db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      _seedBook(db);
      repo = LocalBookNoteRepository(db);
    });

    test('CRUD round trip', () async {
      final note = Note(
        id: 'n1',
        bookId: _bookId,
        text: 'first',
        page: 12,
        createdAt: _created,
      );
      await repo.addNote(note);
      expect(await repo.getNote('n1'), note);

      final updated = note.copyWith(
        text: 'edited',
        updatedAt: _created.add(const Duration(days: 1)),
      );
      expect(await repo.updateNote(updated), isTrue);
      expect((await repo.getNote('n1'))!.text, 'edited');
      expect((await repo.getNote('n1'))!.updatedAt, updated.updatedAt);

      expect(await repo.deleteNote('n1'), isTrue);
      expect(await repo.getNote('n1'), isNull);
      expect(await repo.deleteNote('n1'), isFalse);
    });

    test('notes are returned newest first', () async {
      for (final day in [1, 5, 3]) {
        await repo.addNote(
          Note(
            id: 'n$day',
            bookId: _bookId,
            text: 'note $day',
            createdAt: _created.add(Duration(days: day)),
          ),
        );
      }
      final notes = await repo.notesForBook(_bookId);
      expect(notes.map((n) => n.id), ['n5', 'n3', 'n1']);
    });

    test('a duplicate id is refused', () async {
      await repo.addNote(
        Note(id: 'n1', bookId: _bookId, text: 'x', createdAt: _created),
      );
      expect(
        () => repo.addNote(
          Note(id: 'n1', bookId: _bookId, text: 'y', createdAt: _created),
        ),
        throwsA(anything),
      );
    });

    test('updating a missing note reports false', () async {
      expect(
        await repo.updateNote(
          Note(id: 'ghost', bookId: _bookId, text: 'x', createdAt: _created),
        ),
        isFalse,
      );
    });

    test('deleting a book cascades to its notes', () async {
      await repo.addNote(
        Note(id: 'n1', bookId: _bookId, text: 'x', createdAt: _created),
      );
      db.execute('DELETE FROM books WHERE id = ?', [_bookId]);
      expect(await repo.notesForBook(_bookId), isEmpty);
    });
  });

  group('bookmarks', () {
    late Database db;
    late BookmarkRepository repo;

    setUp(() {
      db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      _seedBook(db);
      repo = LocalBookmarkRepository(db);
    });

    test('CRUD round trip, ascending by page', () async {
      for (final page in [30, 10, 20]) {
        await repo.addBookmark(
          Bookmark(
            id: 'bm$page',
            bookId: _bookId,
            page: page,
            createdAt: _created,
          ),
        );
      }
      expect((await repo.bookmarksForBook(_bookId)).map((b) => b.page), [
        10,
        20,
        30,
      ]);

      expect(await repo.bookmarkAt(_bookId, 20), isNotNull);
      expect(await repo.deleteBookmark('bm20'), isTrue);
      expect(await repo.bookmarkAt(_bookId, 20), isNull);
      expect(await repo.deleteBookmark('bm20'), isFalse);
    });

    test('a second bookmark on the same page is refused', () async {
      await repo.addBookmark(
        Bookmark(id: 'a', bookId: _bookId, page: 41, createdAt: _created),
      );
      expect(
        () => repo.addBookmark(
          Bookmark(id: 'b', bookId: _bookId, page: 41, createdAt: _created),
        ),
        throwsA(isA<DuplicateBookmarkException>()),
      );
      expect((await repo.bookmarksForBook(_bookId)), hasLength(1));
    });

    test('the same page in a different book is allowed', () async {
      db.execute(
        "INSERT INTO books (id, title, author, cover_url, genres) "
        "VALUES ('b2','T2','A2','','[]')",
      );
      await repo.addBookmark(
        Bookmark(id: 'a', bookId: _bookId, page: 41, createdAt: _created),
      );
      await repo.addBookmark(
        Bookmark(id: 'b', bookId: 'b2', page: 41, createdAt: _created),
      );
      expect(await repo.allBookmarks(), hasLength(2));
    });

    test('the label is stored and returned', () async {
      await repo.addBookmark(
        Bookmark(
          id: 'a',
          bookId: _bookId,
          page: 7,
          label: 'the good bit',
          createdAt: _created,
        ),
      );
      expect((await repo.bookmarkAt(_bookId, 7))!.label, 'the good bit');
    });
  });

  group('quotes', () {
    late Database db;
    late BookQuoteRepository repo;

    setUp(() {
      db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      _seedBook(db);
      repo = LocalBookQuoteRepository(db);
    });

    test('CRUD round trip', () async {
      final quote = Quote(
        id: 'q1',
        bookId: _bookId,
        text: 'We read to know we are not alone.',
        page: 5,
        createdAt: _created,
      );
      await repo.addQuote(quote);
      expect(await repo.getQuote('q1'), quote);

      expect(
        await repo.updateQuote(
          quote.copyWith(
            text: 'edited',
            updatedAt: _created.add(const Duration(hours: 1)),
          ),
        ),
        isTrue,
      );
      expect((await repo.getQuote('q1'))!.text, 'edited');

      expect(await repo.deleteQuote('q1'), isTrue);
      expect(await repo.getQuote('q1'), isNull);
      expect(await repo.deleteQuote('q1'), isFalse);
    });

    test('a page is optional', () async {
      await repo.addQuote(
        Quote(id: 'q', bookId: _bookId, text: 'x', createdAt: _created),
      );
      expect((await repo.quotesForBook(_bookId)).single.page, isNull);
    });

    test('V4 quotes upgrade with favorites defaulted off', () async {
      final oldDb = sqlite3.open(':memory:');
      addTearDown(oldDb.dispose);
      oldDb.execute('CREATE TABLE books (id TEXT PRIMARY KEY)');
      oldDb.execute('''
        CREATE TABLE book_quotes (
          id TEXT PRIMARY KEY,
          book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
          text TEXT NOT NULL,
          page INTEGER,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )''');
      oldDb.execute("INSERT INTO books VALUES ('b')");
      oldDb.execute(
        "INSERT INTO book_quotes VALUES "
        "('q', 'b', 'Saved before upgrade', NULL, '2026-01-01T00:00:00Z', "
        "'2026-01-01T00:00:00Z')",
      );
      oldDb.execute('PRAGMA user_version = 4');

      migrateShelfDatabase(oldDb);

      expect(
        (await LocalBookQuoteRepository(oldDb).allQuotes()).single.isFavorite,
        isFalse,
      );
      expect(
        oldDb.select('PRAGMA user_version').single.values.first,
        shelfSchemaVersion,
      );
    });

    test('favorites and personal quotes persist in SQLite', () async {
      await repo.addQuote(
        Quote(
          id: 'q-fav',
          bookId: _bookId,
          text: 'Keep this',
          createdAt: _created,
        ),
      );
      expect(await repo.setFavorite(id: 'q-fav', isFavorite: true), isTrue);
      expect((await repo.getQuote('q-fav'))!.isFavorite, isTrue);

      final personal = PersonalQuote(
        id: 'personal-1',
        text: 'A line from me.',
        createdAt: _created,
      );
      await repo.addPersonalQuote(personal);
      expect(
        await repo.setFavorite(id: 'personal-1', isFavorite: true),
        isTrue,
      );
      expect((await repo.allPersonalQuotes()).single.isFavorite, isTrue);
      expect(await repo.deletePersonalQuote('personal-1'), isTrue);
      expect(await repo.allPersonalQuotes(), isEmpty);
    });

    test(
      'personal quote edits persist without clearing its favorite',
      () async {
        final personal = PersonalQuote(
          id: 'personal-edit',
          text: 'Before editing.',
          isFavorite: true,
          createdAt: _created,
        );
        await repo.addPersonalQuote(personal);

        final existing = await repo.getPersonalQuote(personal.id);
        expect(existing, isNotNull);
        expect(
          await repo.updatePersonalQuote(
            existing!.copyWith(
              text: 'After editing.',
              updatedAt: _created.add(const Duration(hours: 1)),
            ),
          ),
          isTrue,
        );
        final updated = await repo.getPersonalQuote(personal.id);
        expect(updated!.text, 'After editing.');
        expect(updated.isFavorite, isTrue);
        expect(updated.createdAt, _created);
        expect(updated.updatedAt, _created.add(const Duration(hours: 1)));
        expect(
          await repo.updatePersonalQuote(
            PersonalQuote(
              id: 'missing',
              text: personal.text,
              createdAt: personal.createdAt,
            ),
          ),
          isFalse,
        );
      },
    );

    test('quotes cascade with their book', () async {
      await repo.addQuote(
        Quote(id: 'q', bookId: _bookId, text: 'x', createdAt: _created),
      );
      db.execute('DELETE FROM books WHERE id = ?', [_bookId]);
      expect(await repo.allQuotes(), isEmpty);
    });
  });

  group('reviews', () {
    late Database db;
    late BookReviewRepository repo;

    setUp(() {
      db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      _seedBook(db);
      repo = LocalBookReviewRepository(db);
    });

    test('one rating per book, replaced on a second write', () async {
      await repo.setReview(
        Review(bookId: _bookId, rating: 3, createdAt: _created),
      );
      await repo.setReview(
        Review(
          bookId: _bookId,
          rating: 5,
          review: 'grew on me',
          createdAt: _created.add(const Duration(days: 1)),
        ),
      );

      final stored = await repo.reviewForBook(_bookId);
      expect(stored!.rating, 5);
      expect(stored.review, 'grew on me');
      expect(await repo.allReviews(), hasLength(1));
    });

    test('a rating alone is valid, with no review text', () async {
      await repo.setReview(
        Review(bookId: _bookId, rating: 4, createdAt: _created),
      );
      expect((await repo.reviewForBook(_bookId))!.review, isNull);
    });

    test('a rating outside 1..5 is refused by the database', () async {
      // The domain constructor blocks this first; the CHECK constraint is the
      // second line of defence for a hand-edited file.
      expect(
        () => db.execute(
          "INSERT INTO book_reviews (book_id, rating, created_at, updated_at) "
          "VALUES ('$_bookId', 9, '2026-01-01T00:00:00Z', '2026-01-01T00:00:00Z')",
        ),
        throwsA(anything),
      );
    });

    test('deleting reports whether anything was removed', () async {
      expect(await repo.deleteReview('nope'), isFalse);
      await repo.setReview(
        Review(bookId: _bookId, rating: 2, createdAt: _created),
      );
      expect(await repo.deleteReview(_bookId), isTrue);
      expect(await repo.reviewForBook(_bookId), isNull);
    });

    test('reviews cascade with their book', () async {
      await repo.setReview(
        Review(bookId: _bookId, rating: 4, createdAt: _created),
      );
      db.execute('DELETE FROM books WHERE id = ?', [_bookId]);
      expect(await repo.allReviews(), isEmpty);
    });
  });

  group('reading goals', () {
    late Database db;
    late ReadingGoalRepository repo;

    setUp(() {
      db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      repo = LocalReadingGoalRepository(db);
    });

    test('one goal per type and period is enforced', () async {
      await repo.upsertGoal(
        ReadingGoal(
          id: 'a',
          type: ReadingGoalType.booksPerYear,
          target: 24,
          year: 2026,
        ),
      );
      final stored = await repo.upsertGoal(
        ReadingGoal(
          id: 'b',
          type: ReadingGoalType.booksPerYear,
          target: 30,
          year: 2026,
        ),
      );

      expect(stored.id, 'a', reason: 'the slot reuses the occupying row id');
      expect(stored.target, 30);
      final all = await repo.getGoals();
      expect(all, hasLength(1));
      expect(all.single.target, 30);
    });

    test('different periods and types are separate slots', () async {
      for (final goal in [
        ReadingGoal(
          id: 'a',
          type: ReadingGoalType.booksPerYear,
          target: 24,
          year: 2026,
        ),
        ReadingGoal(
          id: 'b',
          type: ReadingGoalType.booksPerYear,
          target: 12,
          year: 2027,
        ),
        ReadingGoal(
          id: 'c',
          type: ReadingGoalType.booksPerMonth,
          target: 4,
          year: 2026,
          month: 10,
        ),
        ReadingGoal(
          id: 'd',
          type: ReadingGoalType.pagesPerMonth,
          target: 1000,
          year: 2026,
          month: 10,
        ),
      ]) {
        await repo.upsertGoal(goal);
      }
      expect(await repo.getGoals(), hasLength(4));
    });

    test(
      'goalForType finds the right slot, treating null as a real value',
      () async {
        await repo.upsertGoal(
          ReadingGoal(
            id: 'y',
            type: ReadingGoalType.booksPerYear,
            target: 24,
            year: 2026,
          ),
        );
        await repo.upsertGoal(
          ReadingGoal(
            id: 'm',
            type: ReadingGoalType.booksPerMonth,
            target: 4,
            year: 2026,
            month: 10,
          ),
        );

        expect(
          (await repo.goalForType(
            ReadingGoalType.booksPerYear,
            year: 2026,
          ))!.id,
          'y',
        );
        expect(
          (await repo.goalForType(
            ReadingGoalType.booksPerMonth,
            year: 2026,
            month: 10,
          ))!.id,
          'm',
        );
        expect(
          await repo.goalForType(ReadingGoalType.booksPerMonth, year: 2026),
          isNull,
          reason: 'a monthly goal must not match a null month',
        );
      },
    );

    test('goals are returned newest period first', () async {
      for (final goal in [
        ReadingGoal(
          id: 'a',
          type: ReadingGoalType.booksPerYear,
          target: 12,
          year: 2026,
        ),
        ReadingGoal(
          id: 'b',
          type: ReadingGoalType.booksPerYear,
          target: 12,
          year: 2028,
        ),
      ]) {
        await repo.upsertGoal(goal);
      }
      expect((await repo.getGoals()).map((g) => g.year), [2028, 2026]);
    });

    test('delete reports whether anything was removed', () async {
      expect(await repo.deleteGoal('ghost'), isFalse);
      await repo.upsertGoal(
        ReadingGoal(
          id: 'a',
          type: ReadingGoalType.booksPerYear,
          target: 12,
          year: 2026,
        ),
      );
      expect(await repo.deleteGoal('a'), isTrue);
      expect(await repo.getGoals(), isEmpty);
    });

    test('an invalid goal cannot be constructed, so cannot be stored', () {
      expect(
        () => ReadingGoal(
          id: 'a',
          type: ReadingGoalType.booksPerMonth,
          target: 4,
          year: 2026,
        ),
        throwsArgumentError,
      );
    });
  });
}
