import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/book_extras.dart';
import '../../../domain/repositories/book_content_repositories.dart';

/// SQLite-backed repositories for the per-book reader content: notes,
/// bookmarks, quotes and the single rating/review.
///
/// Grouped in one file because they are four tiny tables over the same
/// `books` parent with identical conventions; splitting them would duplicate
/// those conventions four times for no isolation gain. Raw rows never leave
/// this file.
class LocalBookNoteRepository implements BookNoteRepository {
  LocalBookNoteRepository(this._db);

  final Database _db;

  static const _table = 'book_notes';

  @override
  Future<List<Note>> notesForBook(String bookId) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE book_id = ? '
      'ORDER BY updated_at DESC, id DESC',
      [bookId],
    );
    return rows.map(_noteFromRow).toList();
  }

  @override
  Future<Note?> getNote(String id) async {
    final rows = _db.select('SELECT * FROM $_table WHERE id = ? LIMIT 1', [id]);
    return rows.isEmpty ? null : _noteFromRow(rows.first);
  }

  @override
  Future<void> addNote(Note note) async {
    _db.execute(
      'INSERT INTO $_table (id, book_id, text, page, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [
        note.id,
        note.bookId,
        note.text,
        note.page,
        _stamp(note.createdAt),
        _stamp(note.updatedAt),
      ],
    );
  }

  @override
  Future<bool> updateNote(Note note) async {
    _db.execute(
      'UPDATE $_table SET text = ?, page = ?, updated_at = ? WHERE id = ?',
      [note.text, note.page, _stamp(note.updatedAt), note.id],
    );
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> deleteNote(String id) async {
    _db.execute('DELETE FROM $_table WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<List<Note>> allNotes() async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY updated_at DESC, id DESC',
    );
    return rows.map(_noteFromRow).toList();
  }

  Note _noteFromRow(Row row) => Note(
    id: row['id'] as String,
    bookId: row['book_id'] as String,
    text: row['text'] as String,
    page: row['page'] as int?,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
  );
}

/// SQLite-backed [BookmarkRepository].
///
/// The duplicate rule lives in the table's `UNIQUE (book_id, page)` constraint;
/// this class translates the constraint violation into a typed
/// [DuplicateBookmarkException] so callers never have to inspect a raw SQLite
/// error to offer a sensible message.
class LocalBookmarkRepository implements BookmarkRepository {
  LocalBookmarkRepository(this._db);

  final Database _db;

  static const _table = 'bookmarks';

  @override
  Future<List<Bookmark>> bookmarksForBook(String bookId) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE book_id = ? ORDER BY page ASC',
      [bookId],
    );
    return rows.map(_bookmarkFromRow).toList();
  }

  @override
  Future<Bookmark?> getBookmark(String id) async {
    final rows = _db.select('SELECT * FROM $_table WHERE id = ? LIMIT 1', [id]);
    return rows.isEmpty ? null : _bookmarkFromRow(rows.first);
  }

  @override
  Future<void> addBookmark(Bookmark bookmark) async {
    if (await bookmarkAt(bookmark.bookId, bookmark.page) != null) {
      throw DuplicateBookmarkException(bookmark.bookId, bookmark.page);
    }
    _db.execute(
      'INSERT INTO $_table (id, book_id, page, label, created_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [
        bookmark.id,
        bookmark.bookId,
        bookmark.page,
        bookmark.label,
        _stamp(bookmark.createdAt),
      ],
    );
  }

  @override
  Future<bool> deleteBookmark(String id) async {
    _db.execute('DELETE FROM $_table WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<Bookmark?> bookmarkAt(String bookId, int page) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE book_id = ? AND page = ? LIMIT 1',
      [bookId, page],
    );
    return rows.isEmpty ? null : _bookmarkFromRow(rows.first);
  }

  @override
  Future<List<Bookmark>> allBookmarks() async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY book_id ASC, page ASC',
    );
    return rows.map(_bookmarkFromRow).toList();
  }

  Bookmark _bookmarkFromRow(Row row) => Bookmark(
    id: row['id'] as String,
    bookId: row['book_id'] as String,
    page: row['page'] as int,
    label: row['label'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
  );
}

/// SQLite-backed [BookQuoteRepository].
class LocalBookQuoteRepository implements BookQuoteRepository {
  LocalBookQuoteRepository(this._db);

  final Database _db;

  static const _table = 'book_quotes';

  @override
  Future<List<Quote>> quotesForBook(String bookId) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE book_id = ? ORDER BY created_at DESC, id DESC',
      [bookId],
    );
    return rows.map(_quoteFromRow).toList();
  }

  @override
  Future<Quote?> getQuote(String id) async {
    final rows = _db.select('SELECT * FROM $_table WHERE id = ? LIMIT 1', [id]);
    return rows.isEmpty ? null : _quoteFromRow(rows.first);
  }

  @override
  Future<void> addQuote(Quote quote) async {
    _db.execute(
      'INSERT INTO $_table '
      '(id, book_id, text, page, is_favorite, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        quote.id,
        quote.bookId,
        quote.text,
        quote.page,
        quote.isFavorite ? 1 : 0,
        _stamp(quote.createdAt),
        _stamp(quote.updatedAt),
      ],
    );
  }

  @override
  Future<bool> updateQuote(Quote quote) async {
    _db.execute(
      'UPDATE $_table SET text = ?, page = ?, is_favorite = ?, updated_at = ? '
      'WHERE id = ?',
      [
        quote.text,
        quote.page,
        quote.isFavorite ? 1 : 0,
        _stamp(quote.updatedAt),
        quote.id,
      ],
    );
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> deleteQuote(String id) async {
    _db.execute('DELETE FROM $_table WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<List<Quote>> allQuotes() async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY created_at DESC, id DESC',
    );
    return rows.map(_quoteFromRow).toList();
  }

  @override
  Future<List<PersonalQuote>> allPersonalQuotes() async {
    final rows = _db.select(
      'SELECT * FROM personal_quotes ORDER BY updated_at DESC, id DESC',
    );
    return rows.map(_personalQuoteFromRow).toList();
  }

  @override
  Future<PersonalQuote?> getPersonalQuote(String id) async {
    final rows = _db.select(
      'SELECT * FROM personal_quotes WHERE id = ? LIMIT 1',
      [id],
    );
    return rows.isEmpty ? null : _personalQuoteFromRow(rows.first);
  }

  @override
  Future<void> addPersonalQuote(PersonalQuote quote) async {
    _db.execute(
      'INSERT INTO personal_quotes '
      '(id, text, is_favorite, created_at, updated_at) VALUES (?, ?, ?, ?, ?)',
      [
        quote.id,
        quote.text,
        quote.isFavorite ? 1 : 0,
        _stamp(quote.createdAt),
        _stamp(quote.updatedAt),
      ],
    );
  }

  @override
  Future<bool> updatePersonalQuote(PersonalQuote quote) async {
    _db.execute(
      'UPDATE personal_quotes SET text = ?, is_favorite = ?, updated_at = ? '
      'WHERE id = ?',
      [quote.text, quote.isFavorite ? 1 : 0, _stamp(quote.updatedAt), quote.id],
    );
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> deletePersonalQuote(String id) async {
    _db.execute('DELETE FROM personal_quotes WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> setFavorite({
    required String id,
    required bool isFavorite,
  }) async {
    _db.execute('UPDATE book_quotes SET is_favorite = ? WHERE id = ?', [
      isFavorite ? 1 : 0,
      id,
    ]);
    if (_db.updatedRows > 0) return true;
    _db.execute('UPDATE personal_quotes SET is_favorite = ? WHERE id = ?', [
      isFavorite ? 1 : 0,
      id,
    ]);
    return _db.updatedRows > 0;
  }

  Quote _quoteFromRow(Row row) => Quote(
    id: row['id'] as String,
    bookId: row['book_id'] as String,
    text: row['text'] as String,
    page: row['page'] as int?,
    isFavorite: (row['is_favorite'] as int) != 0,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
  );

  PersonalQuote _personalQuoteFromRow(Row row) => PersonalQuote(
    id: row['id'] as String,
    text: row['text'] as String,
    isFavorite: (row['is_favorite'] as int) != 0,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
  );
}

/// SQLite-backed [BookReviewRepository].
///
/// `book_id` is the primary key, so "one rating per book" is a storage
/// invariant: a second write replaces rather than duplicating.
class LocalBookReviewRepository implements BookReviewRepository {
  LocalBookReviewRepository(this._db);

  final Database _db;

  static const _table = 'book_reviews';

  @override
  Future<Review?> reviewForBook(String bookId) async {
    final rows = _db.select('SELECT * FROM $_table WHERE book_id = ? LIMIT 1', [
      bookId,
    ]);
    return rows.isEmpty ? null : _reviewFromRow(rows.first);
  }

  @override
  Future<void> setReview(Review review) async {
    _db.execute(
      'INSERT OR REPLACE INTO $_table '
      '(book_id, rating, review, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [
        review.bookId,
        review.rating,
        review.review,
        _stamp(review.createdAt),
        _stamp(review.updatedAt),
      ],
    );
  }

  @override
  Future<bool> deleteReview(String bookId) async {
    _db.execute('DELETE FROM $_table WHERE book_id = ?', [bookId]);
    return _db.updatedRows > 0;
  }

  @override
  Future<List<Review>> allReviews() async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY updated_at DESC, book_id ASC',
    );
    return rows.map(_reviewFromRow).toList();
  }

  Review _reviewFromRow(Row row) => Review(
    bookId: row['book_id'] as String,
    rating: row['rating'] as int,
    review: row['review'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
  );
}

String _stamp(DateTime utc) => utc.toUtc().toIso8601String();
