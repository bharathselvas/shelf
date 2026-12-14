import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../domain/models/book.dart';
import '../../domain/models/book_extras.dart';
import '../../domain/models/reading_goal.dart';
import '../../domain/models/reading_session.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/models/shelf_import.dart';
import '../../domain/models/user_profile.dart';
import '../local/book_row_mapper.dart';

/// Exports and imports the reader's whole Shelf, in a versioned portable JSON
/// format.
///
/// ## Versions
///
/// * **v1** — profile, books, shelf entries, settings.
/// * **v2** — the same shape, exported by the pre-analytics build.
/// * **v3** — adds reading sessions, goals, notes, bookmarks, quotes and
///   reviews: everything this app persisted at the time.
/// * **v4** — adds quote favorites and personal quotes.
/// * **v5** — adds book acquisition details.
///
/// Versions 1–5 are accepted on import. A v1 or v2 file imports as a library
/// with no reading history, goals or per-book content — which is exactly what
/// it contains — rather than being rejected. Exporting always writes v5, so a
/// reader who exports now and imports on an older build keeps their library,
/// their shelf and their settings, and loses only the newer sections (which
/// that build cannot represent). **No user data is silently discarded on the
/// way in**: anything a file cannot express is simply absent from it.
///
/// ## Design rules
///
/// * Export contains only user data. It can never contain tokens, keys or
///   credentials, because those never enter the tables this service reads.
/// * Import never writes on parse: it validates, normalizes and produces a
///   [ShelfImportData] preview; only [applyImport] touches the database, in a
///   single transaction — a failure leaves existing data untouched.
/// * The import conflict policy is **replace**: a successful import fully
///   substitutes the current library and all of its reading data. It never
///   merges, so there is no silent field-level choice to make.
/// * Normalization applies the domain invariants after structural validation.
class ShelfTransferService {
  ShelfTransferService(this._db);

  /// The version this build writes.
  static const int currentVersion = 5;

  /// Every version this build can read.
  static const List<int> supportedVersions = [1, 2, 3, 4, 5];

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
      'version': currentVersion,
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
              // Full Google Books metadata, so an export/import round trip does
              // not quietly strip a shelf of its publisher, dates and links.
              'publisher': b.publisher,
              'publishedDate': b.publishedDate,
              'language': b.language,
              'isbn10': b.isbn10,
              'isbn13': b.isbn13,
              'previewLink': b.previewLink,
              'infoLink': b.infoLink,
              'saleability': b.saleability,
              'listPrice': b.listPrice,
              'listPriceCurrency': b.listPriceCurrency,
              'retailPrice': b.retailPrice,
              'retailPriceCurrency': b.retailPriceCurrency,
              'buyLink': b.buyLink,
              'source': b.source,
              'price': b.price,
              'currency': b.currency,
              'acquiredDate': b.acquiredDate?.toIso8601String(),
            },
          )
          .toList(),
      'shelf': shelf,
      'settings': {
        'readingGoal': int.tryParse(settings['readingGoal'] ?? '') ?? 12,
        'appearance': settings['appearance'] ?? 'light',
      },
      'sessions': _db
          .select('SELECT * FROM reading_sessions ORDER BY started_at, rowid')
          .map(
            (e) => {
              'id': e['id'],
              'bookId': e['book_id'],
              'startedAt': e['started_at'],
              'endedAt': e['ended_at'],
              'startPage': e['start_page'],
              'endPage': e['end_page'],
            },
          )
          .toList(),
      'goals': _db
          .select(
            'SELECT * FROM reading_goals ORDER BY period_year, period_month, type',
          )
          .map(
            (e) => {
              'id': e['id'],
              'type': e['type'],
              'target': e['target'],
              'year': e['period_year'],
              'month': e['period_month'],
            },
          )
          .toList(),
      'notes': _db
          .select('SELECT * FROM book_notes ORDER BY created_at, id')
          .map(
            (e) => {
              'id': e['id'],
              'bookId': e['book_id'],
              'text': e['text'],
              'page': e['page'],
              'createdAt': e['created_at'],
              'updatedAt': e['updated_at'],
            },
          )
          .toList(),
      'personalQuotes': _db
          .select('SELECT * FROM personal_quotes ORDER BY created_at, id')
          .map(
            (e) => {
              'id': e['id'],
              'text': e['text'],
              'isFavorite': (e['is_favorite'] as int) != 0,
              'createdAt': e['created_at'],
              'updatedAt': e['updated_at'],
            },
          )
          .toList(),
      'bookmarks': _db
          .select('SELECT * FROM bookmarks ORDER BY book_id, page')
          .map(
            (e) => {
              'id': e['id'],
              'bookId': e['book_id'],
              'page': e['page'],
              'label': e['label'],
              'createdAt': e['created_at'],
            },
          )
          .toList(),
      'quotes': _db
          .select('SELECT * FROM book_quotes ORDER BY created_at, id')
          .map(
            (e) => {
              'id': e['id'],
              'bookId': e['book_id'],
              'text': e['text'],
              'page': e['page'],
              'createdAt': e['created_at'],
              'updatedAt': e['updated_at'],
              'isFavorite': (e['is_favorite'] as int) != 0,
            },
          )
          .toList(),
      'reviews': _db
          .select('SELECT * FROM book_reviews ORDER BY book_id')
          .map(
            (e) => {
              'bookId': e['book_id'],
              'rating': e['rating'],
              'review': e['review'],
              'createdAt': e['created_at'],
              'updatedAt': e['updated_at'],
            },
          )
          .toList(),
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
      throw const ShelfImportException(
        'invalidJson',
        'Backup must be a JSON object.',
      );
    }
    final map = decoded.cast<String, Object?>();

    if (map['format'] != 'shelf') {
      throw const ShelfImportException(
        'wrongFormat',
        'This file is not a Shelf export.',
      );
    }
    final version = map['version'];
    if (version is! int || !supportedVersions.contains(version)) {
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
    final knownBookIds = {for (final b in books) b.id};

    // The per-book sections (v3+) all reference books, so they are validated
    // against the same set the shelf was validated against. A reference to a
    // book the file does not contain is an error, not something to drop.
    return ShelfImportData(
      profile: profile,
      books: books,
      shelf: shelf,
      readingGoal: settings.$1,
      appearance: settings.$2,
      exportedAt: exportedAt,
      sessions: _parseSessions(map['sessions'], knownBookIds),
      goals: _parseGoals(map['goals']),
      notes: _parseNotes(map['notes'], knownBookIds),
      bookmarks: _parseBookmarks(map['bookmarks'], knownBookIds),
      quotes: _parseQuotes(map['quotes'], knownBookIds),
      personalQuotes: _parsePersonalQuotes(map['personalQuotes']),
      reviews: _parseReviews(map['reviews'], knownBookIds),
    );
  }

  /// Atomically replaces the current data with [data].
  ///
  /// Single transaction: any failure rolls everything back, so a partial
  /// import can never be observed.
  Future<void> applyImport(ShelfImportData data) async {
    _db.execute('BEGIN IMMEDIATE');
    try {
      // Child tables first: every one of these references `books`, and foreign
      // keys are on, so deleting a parent row before its children would fail.
      _db.execute('DELETE FROM reading_sessions');
      _db.execute('DELETE FROM reading_goals');
      _db.execute('DELETE FROM book_notes');
      _db.execute('DELETE FROM bookmarks');
      _db.execute('DELETE FROM book_quotes');
      _db.execute('DELETE FROM personal_quotes');
      _db.execute('DELETE FROM book_reviews');
      _db.execute('DELETE FROM shelf_entries');
      _db.execute('DELETE FROM books');
      // The API key and daily goal belong to this device, not to the backup.
      _db.execute(
        'DELETE FROM settings WHERE key NOT IN '
        "('googleBooksApiKey', 'dailyGoalMinutes')",
      );

      // Only touched when the backup actually carries an identity. A file with
      // no profile leaves the existing one in place rather than deleting it:
      // "this backup does not mention your name" is not "you have no name".
      final profile = data.profile;
      if (profile != null) {
        _db.execute('DELETE FROM profiles');
        _db.execute(
          'INSERT INTO profiles (id, name, avatar_url, member_since) VALUES (?, ?, ?, ?)',
          [profile.id, profile.name, profile.avatarUrl, profile.memberSince],
        );
      }
      for (final book in data.books) {
        _db.execute(
          'INSERT INTO books ($bookInsertColumns) '
          'VALUES (${List.filled(bookInsertValues(book).length, '?').join(', ')})',
          bookInsertValues(book),
        );
      }
      for (final entry in data.shelf) {
        _db.execute(
          'INSERT INTO shelf_entries (book_id, status, current_page) VALUES (?, ?, ?)',
          [entry.id, entry.status.name, entry.currentPage],
        );
      }
      for (final session in data.sessions) {
        _db.execute(
          'INSERT INTO reading_sessions '
          '(id, book_id, started_at, ended_at, start_page, end_page) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [
            session.id,
            session.bookId,
            session.startedAt.toUtc().toIso8601String(),
            session.endedAt.toUtc().toIso8601String(),
            session.startPage,
            session.endPage,
          ],
        );
      }
      for (final goal in data.goals) {
        _db.execute(
          'INSERT INTO reading_goals '
          '(id, type, target, period_year, period_month, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            goal.id,
            goal.type.storageKey,
            goal.target,
            goal.year,
            goal.month,
            DateTime.now().toUtc().toIso8601String(),
            DateTime.now().toUtc().toIso8601String(),
          ],
        );
      }
      for (final note in data.notes) {
        _db.execute(
          'INSERT INTO book_notes '
          '(id, book_id, text, page, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [
            note.id,
            note.bookId,
            note.text,
            note.page,
            note.createdAt.toUtc().toIso8601String(),
            note.updatedAt.toUtc().toIso8601String(),
          ],
        );
      }
      for (final bookmark in data.bookmarks) {
        _db.execute(
          'INSERT INTO bookmarks (id, book_id, page, label, created_at) '
          'VALUES (?, ?, ?, ?, ?)',
          [
            bookmark.id,
            bookmark.bookId,
            bookmark.page,
            bookmark.label,
            bookmark.createdAt.toUtc().toIso8601String(),
          ],
        );
      }
      for (final quote in data.quotes) {
        _db.execute(
          'INSERT INTO book_quotes '
          '(id, book_id, text, page, is_favorite, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            quote.id,
            quote.bookId,
            quote.text,
            quote.page,
            quote.isFavorite ? 1 : 0,
            quote.createdAt.toUtc().toIso8601String(),
            quote.updatedAt.toUtc().toIso8601String(),
          ],
        );
      }
      for (final quote in data.personalQuotes) {
        _db.execute(
          'INSERT INTO personal_quotes '
          '(id, text, is_favorite, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?)',
          [
            quote.id,
            quote.text,
            quote.isFavorite ? 1 : 0,
            quote.createdAt.toUtc().toIso8601String(),
            quote.updatedAt.toUtc().toIso8601String(),
          ],
        );
      }
      for (final review in data.reviews) {
        _db.execute(
          'INSERT INTO book_reviews '
          '(book_id, rating, review, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?)',
          [
            review.bookId,
            review.rating,
            review.review,
            review.createdAt.toUtc().toIso8601String(),
            review.updatedAt.toUtc().toIso8601String(),
          ],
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

  /// An optional timestamp: absent or null is allowed (older backups did not
  /// always carry one), but a value that is present and unparseable rejects the
  /// import. Silently substituting "now" would reorder the reader's notes and
  /// quotes without telling them.
  DateTime? _optionalDate(Map<String, Object?> m, String key) {
    final value = m[key];
    if (value == null) return null;
    final parsed = _parseDate(value);
    if (parsed == null) {
      throw ShelfImportException(
        'invalidField',
        '$key must be a valid timestamp or null.',
      );
    }
    return parsed;
  }

  /// A required string field, or a rejected import.
  String _required(Map<String, Object?> m, String key, {String? label}) {
    final value = m[key];
    if (value is! String || value.isEmpty) {
      throw ShelfImportException(
        'invalidField',
        '${label ?? key} is required.',
      );
    }
    return value;
  }

  /// A required non-negative integer field.
  int _requiredInt(Map<String, Object?> m, String key, {String? label}) {
    final value = m[key];
    if (value is! int || value < 0) {
      throw ShelfImportException(
        'invalidField',
        '${label ?? key} must be a non-negative integer.',
      );
    }
    return value;
  }

  /// An optional non-negative integer field; `null` is allowed.
  int? _optionalPage(Map<String, Object?> m) {
    final value = m['page'];
    if (value == null) return null;
    if (value is! int || value < 0) {
      throw const ShelfImportException(
        'invalidField',
        'page must be a non-negative integer or null.',
      );
    }
    return value;
  }

  /// An optional string field; `null` and blank both normalise to `null`.
  String? _optionalString(Map<String, Object?> m, String key) {
    final value = m[key];
    if (value == null) return null;
    if (value is! String) {
      throw ShelfImportException('invalidField', '$key must be a string.');
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  bool _optionalBool(Map<String, Object?> m, String key) {
    final value = m[key];
    if (value == null) return false;
    if (value is! bool) {
      throw ShelfImportException('invalidField', '$key must be a boolean.');
    }
    return value;
  }

  /// Verifies a `bookId` reference against the books the file actually
  /// contains.
  String _resolveBook(Map<String, Object?> m, Set<String> knownBookIds) {
    final bookId = _required(m, 'bookId');
    if (!knownBookIds.contains(bookId)) {
      throw const ShelfImportException(
        'unknownBookRef',
        'An entry references a book that is not in the backup.',
      );
    }
    return bookId;
  }

  Map<String, Object?> _asMap(Object? value, String what) {
    if (value is! Map) {
      throw ShelfImportException('invalidField', 'Invalid $what.');
    }
    return value.cast<String, Object?>();
  }

  List<Object?> _asList(Object? value, String what) {
    if (value == null) return const [];
    if (value is! List) {
      throw ShelfImportException('invalidField', '$what must be a list.');
    }
    return value;
  }

  /// The backup's identity, or `null` when the file simply has no profile.
  ///
  /// An absent profile is not an error: it means the export came from a
  /// database with no profile row, and the honest reading is "there is nothing
  /// here to restore". A *malformed* profile is still rejected — only absence
  /// is tolerated, so a hand-edited file cannot silently blank out a reader's
  /// name by omitting a field.
  UserProfile? _parseProfile(Object? value) {
    if (value == null) return null;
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
    final items = _asList(value, 'books');
    final books = <Book>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'book entry');
      final id = _required(m, 'id');
      final title = _required(m, 'title');
      final author = _required(m, 'author');
      final coverUrl = m['coverUrl'];
      if (coverUrl is! String) {
        throw const ShelfImportException(
          'invalidField',
          'coverUrl is required.',
        );
      }
      final synopsis = _optionalString(m, 'synopsis');
      final genres = m['genres'];
      if (genres is! List || genres.any((g) => g is! String)) {
        throw const ShelfImportException(
          'invalidField',
          'genres must be a string list.',
        );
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
      double? price(String key) {
        final v = m[key];
        if (v == null) return null;
        if (v is! num || !v.isFinite || v < 0) {
          throw ShelfImportException(
            'invalidField',
            '$key must be a finite non-negative number.',
          );
        }
        return v.toDouble();
      }

      final acquiredDateValue = m['acquiredDate'];
      final acquiredDate = _parseDate(acquiredDateValue);
      if (acquiredDateValue != null && acquiredDate == null) {
        throw const ShelfImportException(
          'invalidField',
          'acquiredDate must be a valid date or null.',
        );
      }
      final currency = _optionalString(m, 'currency') ?? 'USD';
      if (currency.trim().isEmpty) {
        throw const ShelfImportException(
          'invalidField',
          'currency must not be empty.',
        );
      }

      books.add(
        Book(
          id: id,
          title: title,
          author: author,
          coverUrl: coverUrl,
          synopsis: synopsis,
          genres: genres.cast<String>().toList(),
          totalPages: totalPages as int?,
          publisher: _optionalString(m, 'publisher'),
          publishedDate: _optionalString(m, 'publishedDate'),
          language: _optionalString(m, 'language'),
          isbn10: _optionalString(m, 'isbn10'),
          isbn13: _optionalString(m, 'isbn13'),
          previewLink: _optionalString(m, 'previewLink'),
          infoLink: _optionalString(m, 'infoLink'),
          saleability: _optionalString(m, 'saleability'),
          listPrice: price('listPrice'),
          listPriceCurrency: _optionalString(m, 'listPriceCurrency'),
          retailPrice: price('retailPrice'),
          retailPriceCurrency: _optionalString(m, 'retailPriceCurrency'),
          buyLink: _optionalString(m, 'buyLink'),
          source: _optionalString(m, 'source') ?? 'Bought',
          price: price('price'),
          currency: currency,
          acquiredDate: acquiredDate,
        ),
      );
    }
    return books;
  }

  List<ShelfBook> _parseShelf(Object? value, List<Book> books) {
    final items = _asList(value, 'shelf');
    final byId = {for (final b in books) b.id: b};
    final shelf = <ShelfBook>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'shelf entry');
      final bookId = _required(m, 'bookId');
      final status = _required(m, 'status');
      if (!ReadingStatus.values.any((s) => s.name == status)) {
        throw const ShelfImportException(
          'invalidEnum',
          'Unknown reading status.',
        );
      }
      final currentPage = _requiredInt(m, 'currentPage');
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
    final m = _asMap(value, 'settings');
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

  List<ReadingSession> _parseSessions(Object? value, Set<String> knownBookIds) {
    final items = _asList(value, 'sessions');
    final sessions = <ReadingSession>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'reading session');
      final id = _required(m, 'id');
      final bookId = _resolveBook(m, knownBookIds);
      final started = _parseDate(m['startedAt']);
      final ended = _parseDate(m['endedAt']);
      if (started == null || ended == null) {
        throw const ShelfImportException(
          'invalidField',
          'Session startedAt/endedAt must be timestamps.',
        );
      }
      final startPage = _requiredInt(m, 'startPage');
      final endPage = _requiredInt(m, 'endPage');
      if (!seen.add(id)) {
        throw const ShelfImportException(
          'duplicateData',
          'Duplicate session id.',
        );
      }
      // The domain constructor enforces end > start and endPage >= startPage,
      // so an impossible session is rejected here rather than written.
      try {
        sessions.add(
          ReadingSession(
            id: id,
            bookId: bookId,
            startedAt: started.toUtc(),
            endedAt: ended.toUtc(),
            startPage: startPage,
            endPage: endPage,
          ),
        );
      } on ArgumentError {
        throw const ShelfImportException(
          'invalidField',
          'A reading session in the backup is not a valid session.',
        );
      }
    }
    return sessions;
  }

  List<ReadingGoal> _parseGoals(Object? value) {
    final items = _asList(value, 'goals');
    final goals = <ReadingGoal>[];
    final seenSlots = <String>{};
    final seenIds = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'reading goal');
      final id = _required(m, 'id');
      final typeKey = _required(m, 'type');
      final type = ReadingGoalType.fromStorageKey(typeKey);
      if (type == null) {
        throw const ShelfImportException(
          'invalidEnum',
          'Unknown reading goal type.',
        );
      }
      final target = _requiredInt(m, 'target');
      final year = _requiredInt(m, 'year');
      final month = m['month'];
      if (month != null && (month is! int || month < 1 || month > 12)) {
        throw const ShelfImportException(
          'invalidField',
          'Goal month must be null or 1..12.',
        );
      }
      if (!seenIds.add(id)) {
        throw const ShelfImportException('duplicateData', 'Duplicate goal id.');
      }
      try {
        final goal = ReadingGoal(
          id: id,
          type: type,
          target: target,
          year: year,
          month: month as int?,
        );
        if (!seenSlots.add(goal.slotKey)) {
          throw const ShelfImportException(
            'duplicateData',
            'Two goals cover the same type and period.',
          );
        }
        goals.add(goal);
      } on ArgumentError {
        throw const ShelfImportException(
          'invalidField',
          'A reading goal in the backup is not valid.',
        );
      }
    }
    return goals;
  }

  List<Note> _parseNotes(Object? value, Set<String> knownBookIds) {
    final items = _asList(value, 'notes');
    final notes = <Note>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'note');
      final id = _required(m, 'id');
      final bookId = _resolveBook(m, knownBookIds);
      final text = _required(m, 'text');
      final page = _optionalPage(m);
      final created = _optionalDate(m, 'createdAt') ?? DateTime.now().toUtc();
      if (!seen.add(id)) {
        throw const ShelfImportException('duplicateData', 'Duplicate note id.');
      }
      try {
        notes.add(
          Note(
            id: id,
            bookId: bookId,
            text: text,
            page: page,
            createdAt: created.toUtc(),
            updatedAt: (_optionalDate(m, 'updatedAt') ?? created).toUtc(),
          ),
        );
      } on ArgumentError {
        throw const ShelfImportException(
          'invalidField',
          'A note in the backup is not valid.',
        );
      }
    }
    return notes;
  }

  List<PersonalQuote> _parsePersonalQuotes(Object? value) {
    final items = _asList(value, 'personalQuotes');
    final quotes = <PersonalQuote>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'personal quote');
      final id = _required(m, 'id');
      final text = _required(m, 'text');
      final created = _optionalDate(m, 'createdAt') ?? DateTime.now().toUtc();
      if (!seen.add(id)) {
        throw const ShelfImportException(
          'duplicateData',
          'Duplicate personal quote id.',
        );
      }
      try {
        quotes.add(
          PersonalQuote(
            id: id,
            text: text,
            isFavorite: _optionalBool(m, 'isFavorite'),
            createdAt: created.toUtc(),
            updatedAt: (_optionalDate(m, 'updatedAt') ?? created).toUtc(),
          ),
        );
      } on ArgumentError {
        throw const ShelfImportException(
          'invalidField',
          'A personal quote in the backup is not valid.',
        );
      }
    }
    return quotes;
  }

  List<Bookmark> _parseBookmarks(Object? value, Set<String> knownBookIds) {
    final items = _asList(value, 'bookmarks');
    final bookmarks = <Bookmark>[];
    final seen = <String>{};
    final seenSlots = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'bookmark');
      final id = _required(m, 'id');
      final bookId = _resolveBook(m, knownBookIds);
      final page = _requiredInt(m, 'page');
      final created = _optionalDate(m, 'createdAt') ?? DateTime.now().toUtc();
      if (!seen.add(id)) {
        throw const ShelfImportException(
          'duplicateData',
          'Duplicate bookmark id.',
        );
      }
      final bookmark = Bookmark(
        id: id,
        bookId: bookId,
        page: page,
        label: _optionalString(m, 'label'),
        createdAt: created.toUtc(),
      );
      // The storage rule is one bookmark per book page; a file that violates it
      // would fail on insert, so it is rejected here with a clear reason.
      if (!seenSlots.add(bookmark.slotKey)) {
        throw const ShelfImportException(
          'duplicateData',
          'Two bookmarks cover the same page of the same book.',
        );
      }
      bookmarks.add(bookmark);
    }
    return bookmarks;
  }

  List<Quote> _parseQuotes(Object? value, Set<String> knownBookIds) {
    final items = _asList(value, 'quotes');
    final quotes = <Quote>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'quote');
      final id = _required(m, 'id');
      final bookId = _resolveBook(m, knownBookIds);
      final text = _required(m, 'text');
      final page = _optionalPage(m);
      final created = _optionalDate(m, 'createdAt') ?? DateTime.now().toUtc();
      if (!seen.add(id)) {
        throw const ShelfImportException(
          'duplicateData',
          'Duplicate quote id.',
        );
      }
      try {
        quotes.add(
          Quote(
            id: id,
            bookId: bookId,
            text: text,
            page: page,
            isFavorite: _optionalBool(m, 'isFavorite'),
            createdAt: created.toUtc(),
            updatedAt: (_optionalDate(m, 'updatedAt') ?? created).toUtc(),
          ),
        );
      } on ArgumentError {
        throw const ShelfImportException(
          'invalidField',
          'A quote in the backup is not valid.',
        );
      }
    }
    return quotes;
  }

  List<Review> _parseReviews(Object? value, Set<String> knownBookIds) {
    final items = _asList(value, 'reviews');
    final reviews = <Review>[];
    final seen = <String>{};
    for (final item in items) {
      final m = _asMap(item, 'review');
      final bookId = _resolveBook(m, knownBookIds);
      final rating = m['rating'];
      if (rating is! int || rating < 1 || rating > 5) {
        throw const ShelfImportException(
          'invalidField',
          'Rating must be between 1 and 5.',
        );
      }
      if (!seen.add(bookId)) {
        throw const ShelfImportException(
          'duplicateData',
          'More than one rating for the same book.',
        );
      }
      final created = _optionalDate(m, 'createdAt') ?? DateTime.now().toUtc();
      try {
        reviews.add(
          Review(
            bookId: bookId,
            rating: rating,
            review: _optionalString(m, 'review'),
            createdAt: created.toUtc(),
            updatedAt: (_optionalDate(m, 'updatedAt') ?? created).toUtc(),
          ),
        );
      } on ArgumentError {
        throw const ShelfImportException(
          'invalidField',
          'A review in the backup is not valid.',
        );
      }
    }
    return reviews;
  }

  List<Book> _mapBooks(List<Row> rows) => rows.map(bookFromRow).toList();
}
