import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

/// Loads the native SQLite library on desktop Linux, where it is commonly
/// shipped only as `libsqlite3.so.0` (a bare `libsqlite3.so` is missing).
/// On mobile the bundled `sqlite3_flutter_libs` provide it directly.
bool _sqliteReady = false;

void _ensureSqlite() {
  if (_sqliteReady) return;
  _sqliteReady = true;
  if (!Platform.isLinux) return;
  try {
    final probe = sqlite3.open(':memory:');
    probe.dispose();
  } catch (_) {
    open.overrideFor(
      OperatingSystem.linux,
      () => DynamicLibrary.open('/lib64/libsqlite3.so.0'),
    );
  }
}

/// Schema history, each step additive and data-preserving:
///
/// * **v1** — `books`, `shelf_entries`, `profiles`, `settings`.
/// * **v2** — Google Books metadata columns on `books`; `total_pages` nullable.
/// * **v3** — `reading_sessions` (Phase 4A).
/// * **v4** — `reading_goals`, `book_notes`, `bookmarks`, `book_quotes`,
///   `book_reviews`: the goals, and the per-book reader content (notes,
///   bookmarks, quotes, ratings).
/// * **v5** — quote favorites and standalone personal quotes.
/// * **v6** — book acquisition source, price, currency and date.
///
/// Every step after v1 only adds schema objects or columns. No table is
/// dropped or rebuilt, so upgrading never resets user data.
const int shelfSchemaVersion = 6;

const _booksTableV2 = '''
  CREATE TABLE books (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    author TEXT NOT NULL,
    cover_url TEXT NOT NULL,
    synopsis TEXT,
    genres TEXT NOT NULL,
    total_pages INTEGER,
    publisher TEXT,
    published_date TEXT,
    language TEXT,
    isbn10 TEXT,
    isbn13 TEXT,
    preview_link TEXT,
    info_link TEXT,
    saleability TEXT,
    list_price REAL,
    list_price_currency TEXT,
    retail_price REAL,
    retail_price_currency TEXT,
    buy_link TEXT
  )''';

void migrateShelfDatabase(Database db) {
  // SQLite keeps foreign keys OFF by default and the pragma is per
  // connection, not stored in the file — so it has to be re-issued on every
  // open, including when the schema is already current. Without it the
  // `ON DELETE CASCADE` on `shelf_entries` and every per-book table is inert
  // and deleting a book can leave orphaned rows behind.
  db.execute('PRAGMA foreign_keys = ON');

  final version = _userVersion(db);
  if (version >= shelfSchemaVersion) return;

  if (version == 0) {
    _createFresh(db);
  } else if (version == 1) {
    _migrateV1ToV2(db);
  }
  // The remaining steps are all additive, so they run in sequence and each is
  // guarded on the schema actually being behind. Fresh databases have already
  // created the current tables, in which case these are no-ops.
  if (_userVersion(db) < 3) _migrateV2ToV3(db);
  if (_userVersion(db) < 4) _migrateV3ToV4(db);
  if (_userVersion(db) < 5) _migrateV4ToV5(db);
  if (_userVersion(db) < 6) _migrateV5ToV6(db);
  db.execute('PRAGMA user_version = $shelfSchemaVersion');
}

int _userVersion(Database db) {
  final rows = db.select('PRAGMA user_version');
  return (rows.first.values.first as int);
}

/// Completed reading sessions.
///
/// `started_at`/`ended_at` are ISO-8601 UTC strings, which sort
/// lexicographically in chronological order — so the history queries can
/// `ORDER BY started_at` directly and still use the index. Pages are plain
/// integers; `pages_read` and `duration` are derived in the domain and are
/// deliberately NOT stored, so a completed session can never drift away from
/// its own recorded page range.
const _readingSessionsTable = '''
    CREATE TABLE IF NOT EXISTS reading_sessions (
      id TEXT PRIMARY KEY,
      book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
      started_at TEXT NOT NULL,
      ended_at TEXT NOT NULL,
      start_page INTEGER NOT NULL,
      end_page INTEGER NOT NULL
    )''';

/// Indexes matching the two shapes the history queries actually take:
/// per-book (`WHERE book_id = ?`) and global recent / date range
/// (`ORDER BY started_at`).
const _readingSessionsIndexes = [
  'CREATE INDEX IF NOT EXISTS idx_reading_sessions_book_id ON reading_sessions(book_id)',
  'CREATE INDEX IF NOT EXISTS idx_reading_sessions_started_at ON reading_sessions(started_at)',
];

const _personalQuotesTable = '''
  CREATE TABLE IF NOT EXISTS personal_quotes (
    id TEXT PRIMARY KEY,
    text TEXT NOT NULL,
    is_favorite INTEGER NOT NULL DEFAULT 0 CHECK (is_favorite IN (0, 1)),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''';

/// Reading goals. One row per (type, period) — enforced by the unique index
/// rather than by application code, so a duplicate can not be written even by
/// a future caller or a hand-edited import.
///
/// `month` is NULL for a yearly goal and 1..12 for a monthly one; that
/// invariant is enforced by the domain constructor, and the unique index
/// treats NULLs as distinct (which is what lets exactly one yearly goal per
/// year exist).
const _readingGoalsTable = '''
    CREATE TABLE IF NOT EXISTS reading_goals (
      id TEXT PRIMARY KEY,
      type TEXT NOT NULL,
      target INTEGER NOT NULL CHECK (target >= 1),
      period_year INTEGER NOT NULL,
      period_month INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      CHECK ((period_month IS NULL) = (type = 'booksPerYear'))
    )''';

const _readingGoalsIndexes = [
  'CREATE UNIQUE INDEX IF NOT EXISTS idx_reading_goals_slot '
      'ON reading_goals(type, period_year, period_month)',
];

/// Reader notes. `page` is NULL for a book-level note.
const _bookNotesTable = '''
    CREATE TABLE IF NOT EXISTS book_notes (
      id TEXT PRIMARY KEY,
      book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
      text TEXT NOT NULL,
      page INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''';

const _bookNotesIndexes = [
  'CREATE INDEX IF NOT EXISTS idx_book_notes_book_id ON book_notes(book_id)',
];

/// Page bookmarks. The UNIQUE (book_id, page) constraint is the duplicate
/// rule: one bookmark per page per book, enforced by storage rather than by
/// hoping every caller checks first.
const _bookmarksTable = '''
    CREATE TABLE IF NOT EXISTS bookmarks (
      id TEXT PRIMARY KEY,
      book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
      page INTEGER NOT NULL CHECK (page >= 0),
      label TEXT,
      created_at TEXT NOT NULL,
      UNIQUE (book_id, page)
    )''';

const _bookmarksIndexes = [
  'CREATE INDEX IF NOT EXISTS idx_bookmarks_book_id ON bookmarks(book_id)',
];

/// Quotes the reader saved by hand. Never extracted from any book text.
const _bookQuotesTable = '''
    CREATE TABLE IF NOT EXISTS book_quotes (
      id TEXT PRIMARY KEY,
      book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
      text TEXT NOT NULL,
      page INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''';

const _bookQuotesIndexes = [
  'CREATE INDEX IF NOT EXISTS idx_book_quotes_book_id ON book_quotes(book_id)',
];

/// The reader's private rating/review. `book_id` is the primary key, so one
/// rating per book is a storage invariant rather than a convention.
const _bookReviewsTable = '''
    CREATE TABLE IF NOT EXISTS book_reviews (
      book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
      rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
      review TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''';

/// Every table added at v4, with its indexes.
///
/// Shared by [_createFresh] and [_migrateV3ToV4] so a fresh install and a
/// migrated one can never drift apart — the same reason
/// [_readingSessionsTable] is shared by v3.
const _v4Objects = <String>[
  _readingGoalsTable,
  ..._readingGoalsIndexes,
  _bookNotesTable,
  ..._bookNotesIndexes,
  _bookmarksTable,
  ..._bookmarksIndexes,
  _bookQuotesTable,
  ..._bookQuotesIndexes,
  _bookReviewsTable,
];

/// Creates the full current schema for a brand-new database.
void _createFresh(Database db) {
  db.execute(_booksTableV2);
  db.execute('''
    CREATE TABLE IF NOT EXISTS shelf_entries (
      book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
      status TEXT NOT NULL,
      current_page INTEGER NOT NULL
    )''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS profiles (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      avatar_url TEXT NOT NULL,
      member_since TEXT NOT NULL
    )''');
  db.execute('''
    CREATE TABLE IF NOT EXISTS settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )''');
  db.execute(_readingSessionsTable);
  for (final index in _readingSessionsIndexes) {
    db.execute(index);
  }
  for (final object in _v4Objects) {
    db.execute(object);
  }
}

/// V2 -> V3: add the `reading_sessions` table, preserving all existing rows.
///
/// Purely additive: no existing table is rebuilt or mutated, so user data is
/// fully retained. Shares its DDL with [_createFresh] so a fresh install and a
/// migrated one cannot drift apart.
void _migrateV2ToV3(Database db) {
  db.execute(_readingSessionsTable);
  for (final index in _readingSessionsIndexes) {
    db.execute(index);
  }
}

/// V3 -> V4: add goals and per-book reader content, preserving all existing rows.
///
/// Purely additive — new tables and indexes only, all `IF NOT EXISTS`. The four
/// per-book tables reference `books(id)` and cascade, so they cost no existing
/// rows anything and can be created in any order.
void _migrateV3ToV4(Database db) {
  for (final object in _v4Objects) {
    db.execute(object);
  }
}

/// V4 -> V5: add quote favorites and standalone personal quotes.
void _migrateV4ToV5(Database db) {
  db.execute(
    'ALTER TABLE book_quotes ADD COLUMN is_favorite '
    'INTEGER NOT NULL DEFAULT 0 CHECK (is_favorite IN (0, 1))',
  );
  db.execute(_personalQuotesTable);
}

/// V5 -> V6: persist where and when each book was acquired.
void _migrateV5ToV6(Database db) {
  db.execute(
    "ALTER TABLE books ADD COLUMN source TEXT NOT NULL DEFAULT 'Bought'",
  );
  db.execute('ALTER TABLE books ADD COLUMN price REAL');
  db.execute(
    "ALTER TABLE books ADD COLUMN currency TEXT NOT NULL DEFAULT 'USD'",
  );
  db.execute('ALTER TABLE books ADD COLUMN acquired_date TEXT');
}

/// Rebuilds `books` with the V2 column set, preserving existing rows.
///
/// `total_pages` becomes nullable and Google Books metadata columns are
/// added (NULL for pre-existing local rows). shelf_entries/profiles/settings
/// are untouched and no user data is reset. Foreign keys are disabled during
/// the swap because the `books` table is dropped and recreated.
void _migrateV1ToV2(Database db) {
  db.execute('PRAGMA foreign_keys = OFF');
  db.execute('BEGIN');
  try {
    db.execute(_booksTableV2.replaceFirst('TABLE books', 'TABLE books_new'));
    db.execute('''
      INSERT INTO books_new
        (id, title, author, cover_url, synopsis, genres, total_pages)
      SELECT id, title, author, cover_url, synopsis, genres, total_pages
      FROM books''');
    db.execute('DROP TABLE books');
    db.execute('ALTER TABLE books_new RENAME TO books');
    db.execute('COMMIT');
  } catch (e) {
    db.execute('ROLLBACK');
    db.execute('PRAGMA foreign_keys = ON');
    rethrow;
  }
  db.execute('PRAGMA foreign_keys = ON');
}

/// Opens (creating if needed) the on-device database.
Future<Database> openShelfDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File(p.join(dir.path, 'shelf.db'));
  final db = sqlite3.open(file.path);
  migrateShelfDatabase(db);
  return db;
}

/// A fully migrated, empty in-memory database. For tests.
Database openInMemoryShelfDatabase() {
  _ensureSqlite();
  final db = sqlite3.open(':memory:');
  migrateShelfDatabase(db);
  return db;
}
