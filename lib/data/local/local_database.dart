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

/// Schema version 2 adds the Google Books metadata columns to `books` and
/// makes `total_pages` nullable (the API does not always report a page
/// count, and the domain never invents one).
const int shelfSchemaVersion = 2;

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
  final version = _userVersion(db);
  if (version >= shelfSchemaVersion) return;

  if (version == 0) {
    _createFresh(db);
  } else if (version == 1) {
    _migrateV1ToV2(db);
  }
  db.execute('PRAGMA user_version = $shelfSchemaVersion');
}

int _userVersion(Database db) {
  final rows = db.select('PRAGMA user_version');
  return (rows.first.values.first as int);
}

/// Creates the full current schema for a brand-new database.
void _createFresh(Database db) {
  db.execute('PRAGMA foreign_keys = ON');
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
  db.execute('PRAGMA user_version = $shelfSchemaVersion');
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
