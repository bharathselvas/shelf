import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../domain/models/book.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/models/shelf_import.dart';
import '../../domain/models/user_profile.dart';
import '../local/book_row_mapper.dart';

/// Exports and imports the reader's whole Shelf, in a versioned portable
/// JSON format (`"format": "shelf", "version": 1`).
///
/// Design rules:
/// * Export contains only user data: profile, book metadata, shelf entries,
///   settings. It can never contain tokens, keys or credentials, because
///   those never enter the tables this service reads.
/// * Import never writes on parse: it validates, normalizes and produces a
///   [ShelfImportData] preview; only [applyImport] touches the database, in a
///   single transaction — a failure leaves existing data untouched.
/// * The import conflict policy is **replace**: a successful import fully
///   substitutes the current library, profile and settings. It never merges,
///   so there is no silent field-level choice to make. Documented in the
///   Settings UI and README.
/// * Normalization applies the [ShelfBook] invariants (finished snaps to full
///   pages, want-to-read resets to zero) after structural validation passes.
class ShelfTransferService {
  ShelfTransferService(this._db);

  final Database _db;

  // ------------------------------------------------------------ export

  /// Builds the portable JSON backup. [exportedAt] is injectable for
  /// deterministic tests.
  Future<String> exportJson({DateTime? exportedAt}) async {
    final stamp = (exportedAt ?? DateTime.now()).toUtc();
    final stampText = stamp.toIso8601String();
    final profileRows = _db.select('SELECT * FROM profiles LIMIT 1');
    final books = _mapBooks(_db.select('SELECT * FROM books ORDER BY title'));
    final shelfRows = _db.select(
      'SELECT book_id, status, current_page FROM shelf_entries ORDER BY rowid',
    );
    final shelf = shelfRows
        .map(
          (e) => {
            'bookId': e['book_id'],
            'status': e['status'],
            'currentPage': e['current_page'],
          },
        )
        .toList();
    final settings = <String, String>{};
    for (final row in _db.select('SELECT key, value FROM settings')) {
      settings[row['key'] as String] = row['value'] as String;
    }

    final payload = <String, Object?>{
      'format': 'shelf',
      'version': 2,
      'exportedAt': stampText,
      'profile': profileRows.isEmpty
          ? null
          : {
              'id': profileRows.first['id'],
              'name': profileRows.first['name'],
              'avatarUrl': profileRows.first['avatar_url'],
              'memberSince': profileRows.first['member_since'],
            },
      'books': books
          .map(
            (b) => {
              'id': b.id,
              'title': b.title,
              'author': b.author,
              'coverUrl': b.coverUrl,
              'synopsis': b.synopsis,
              'genres': b.genres,
              'totalPages': b.totalPages,
            },
          )
          .toList(),
      'shelf': shelf,
      'settings': {
        'readingGoal': int.tryParse(settings['readingGoal'] ?? '') ?? 12,
        'appearance': settings['appearance'] ?? 'light',
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  // ------------------------------------------------------------- import

  /// Parses and validates a backup without touching the database.
  ///
  /// Throws [ShelfImportException] with a stable code on any problem.
  ShelfImportData parseImport(String jsonText) {
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw const ShelfImportException('invalidJson', 'Not valid JSON.');
    }
    if (decoded is! Map) {
      throw const ShelfImportException('invalidJson', 'Backup must be a JSON object.');
    }
    final map = decoded.cast<String, Object?>();

    if (map['format'] != 'shelf') {
      throw const ShelfImportException(
        'wrongFormat',
        'This file is not a Shelf export.',
      );
    }
    final version = map['version'];
    if (version is! int || (version != 1 && version != 2)) {
      throw const ShelfImportException(
        'unsupportedVersion',
        'This backup version is not supported.',
      );
    }

    final exportedAt = _parseDate(map['exportedAt']);
    if (exportedAt == null) {
      throw const ShelfImportException(
        'invalidField',
        'Missing or invalid exportedAt timestamp.',
      );
    }

    final profile = _parseProfile(map['profile']);
    final books = _parseBooks(map['books']);
    final shelf = _parseShelf(map['shelf'], books);
    final settings = _parseSettings(map['settings']);

    return ShelfImportData(
      profile: profile,
      books: books,
      shelf: shelf,
      readingGoal: settings.$1,
      appearance: settings.$2,
      exportedAt: exportedAt,
    );
  }

  /// Atomically replaces the current data with [data].
  ///
  /// Single transaction: any failure rolls everything back, so a partial
  /// import can never be observed.
  Future<void> applyImport(ShelfImportData data) async {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM shelf_entries');
      _db.execute('DELETE FROM books');
      _db.execute('DELETE FROM profiles');
      _db.execute('DELETE FROM settings');

      _db.execute(
        'INSERT INTO profiles (id, name, avatar_url, member_since) VALUES (?, ?, ?, ?)',
        [
          data.profile.id,
          data.profile.name,
          data.profile.avatarUrl,
          data.profile.memberSince,
        ],
      );
      for (final book in data.books) {
        _db.execute(
          'INSERT INTO books ($bookInsertColumns) '
          'VALUES (${List.filled(20, '?').join(', ')})',
          bookInsertValues(book),
        );
      }
      for (final entry in data.shelf) {
        _db.execute(
          'INSERT INTO shelf_entries (book_id, status, current_page) VALUES (?, ?, ?)',
          [entry.id, entry.status.name, entry.currentPage],
        );
      }
      _db.execute(
        'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
        ['readingGoal', '${data.readingGoal}'],
      );
      _db.execute(
        'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
        ['appearance', data.appearance],
      );
      _db.execute('COMMIT');
      return;
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // ------------------------------------------------------------- parsing

  DateTime? _parseDate(Object? value) {
    if (value is! String) return null;
    try {
      return DateTime.parse(value);
    } catch (_) {
      return null;
    }
  }

  UserProfile _parseProfile(Object? value) {
    if (value == null) {
      throw const ShelfImportException('invalidField', 'Missing profile.');
    }
    final p = value as Map?;
    if (p == null) {
      throw const ShelfImportException('invalidField', 'Invalid profile.');
    }
    final id = p['id'];
    final name = p['name'];
    final avatarUrl = p['avatarUrl'];
    final memberSince = p['memberSince'];
    if (id is! String || id.isEmpty) {
      throw const ShelfImportException('invalidField', 'Profile id missing.');
    }
    if (name is! String || name.isEmpty) {
      throw const ShelfImportException('invalidField', 'Profile name missing.');
    }
    if (avatarUrl is! String || memberSince is! String) {
      throw const ShelfImportException(
        'invalidField',
        'Profile avatarUrl/memberSince invalid.',
      );
    }
    return UserProfile(
      id: id,
      name: name,
      avatarUrl: avatarUrl,
      memberSince: memberSince,
    );
  }

  List<Book> _parseBooks(Object? value) {
    if (value is! List) {
      throw const ShelfImportException('invalidField', 'books must be a list.');
    }
    final books = <Book>[];
    final seen = <String>{};
    for (final item in value) {
      if (item is! Map) {
        throw const ShelfImportException('invalidField', 'Invalid book entry.');
      }
      final m = item.cast<String, Object?>();
      final id = m['id'];
      final title = m['title'];
      final author = m['author'];
      final coverUrl = m['coverUrl'];
      if (id is! String || id.isEmpty || title is! String || title.isEmpty ||
          author is! String || author.isEmpty || coverUrl is! String) {
        throw const ShelfImportException('invalidField', 'Book fields missing.');
      }
      final synopsis = m['synopsis'];
      if (synopsis != null && synopsis is! String) {
        throw const ShelfImportException('invalidField', 'Invalid synopsis.');
      }
      final genres = m['genres'];
      if (genres is! List || genres.any((g) => g is! String)) {
        throw const ShelfImportException('invalidField', 'genres must be a string list.');
      }
      final totalPages = m['totalPages'];
      if (totalPages != null && (totalPages is! int || totalPages < 0)) {
        throw const ShelfImportException(
          'invalidField',
          'totalPages must be a non-negative integer or null.',
        );
      }
      if (!seen.add(id)) {
        throw const ShelfImportException(
          'duplicateData',
          'Duplicate book id in backup.',
        );
      }
      books.add(
        Book(
          id: id,
          title: title,
          author: author,
          coverUrl: coverUrl,
          synopsis: synopsis as String?,
          genres: genres.cast<String>().toList(),
          totalPages: totalPages as int?,
        ),
      );
    }
    return books;
  }

  List<ShelfBook> _parseShelf(Object? value, List<Book> books) {
    if (value is! List) {
      throw const ShelfImportException('invalidField', 'shelf must be a list.');
    }
    final byId = {for (final b in books) b.id: b};
    final shelf = <ShelfBook>[];
    final seen = <String>{};
    for (final item in value) {
      if (item is! Map) {
        throw const ShelfImportException('invalidField', 'Invalid shelf entry.');
      }
      final m = item.cast<String, Object?>();
      final bookId = m['bookId'];
      final status = m['status'];
      final currentPage = m['currentPage'];
      if (bookId is! String || bookId.isEmpty) {
        throw const ShelfImportException('invalidField', 'Shelf bookId missing.');
      }
      if (status is! String ||
          !ReadingStatus.values.any((s) => s.name == status)) {
        throw const ShelfImportException(
          'invalidEnum',
          'Unknown reading status.',
        );
      }
      if (currentPage is! int || currentPage < 0) {
        throw const ShelfImportException(
          'invalidField',
          'currentPage must be a non-negative integer.',
        );
      }
      final book = byId[bookId];
      if (book == null) {
        throw const ShelfImportException(
          'unknownBookRef',
          'Shelf entry references a missing book.',
        );
      }
      if (book.totalPages != null && currentPage > book.totalPages!) {
        throw const ShelfImportException(
          'invalidField',
          'currentPage exceeds totalPages.',
        );
      }
      if (!seen.add(bookId)) {
        throw const ShelfImportException(
          'duplicateData',
          'Duplicate shelf entry.',
        );
      }
      // Apply the ShelfBook invariants as the final normalization step.
      final entry = ShelfBook(
        book: book,
        status: ReadingStatus.values.byName(status),
        currentPage: currentPage,
      );
      shelf.add(entry.withStatus(entry.status));
    }
    return shelf;
  }

  (int, String) _parseSettings(Object? value) {
    if (value == null) return (12, 'light');
    if (value is! Map) {
      throw const ShelfImportException('invalidField', 'Invalid settings.');
    }
    final m = value.cast<String, Object?>();
    final goal = m['readingGoal'];
    final appearance = m['appearance'];
    if (goal is! int || goal < 1) {
      throw const ShelfImportException(
        'invalidField',
        'readingGoal must be a positive integer.',
      );
    }
    if (appearance is! String || appearance.isEmpty) {
      throw const ShelfImportException(
        'invalidField',
        'appearance is required.',
      );
    }
    return (goal, appearance);
  }

  List<Book> _mapBooks(List<Row> rows) => rows.map(bookFromRow).toList();
}
