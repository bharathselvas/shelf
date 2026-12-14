import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/book.dart';
import '../../../domain/models/reading_status.dart';
import '../../../domain/models/shelf_book.dart';
import '../../../domain/repositories/shelf_repository.dart';
import 'book_row_mapper.dart';

/// SQLite-backed [ShelfRepository] over `books` + `shelf_entries`.
///
/// Every mutation applies the [ShelfBook] invariants before writing, so the
/// stored rows always satisfy the domain invariants: finished snaps to the
/// full page count, want-to-read resets to zero, page numbers are clamped.
class LocalShelfRepository implements ShelfRepository {
  LocalShelfRepository(this._db);

  final Database _db;

  Row? _entryRow(String bookId) {
    final rows = _db.select(
      'SELECT b.*, e.status AS status, e.current_page AS current_page '
      'FROM shelf_entries e JOIN books b ON b.id = e.book_id '
      'WHERE e.book_id = ?',
      [bookId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  ShelfBook _shelfFromRow(Row row) => ShelfBook(
    book: bookFromRow(row),
    status: ReadingStatus.values.byName(row['status'] as String),
    currentPage: row['current_page'] as int,
  );

  @override
  Future<List<ShelfBook>> getShelf() async {
    // rowid keeps the reader's insertion order, matching the mock backend.
    final rows = _db.select(
      'SELECT b.*, e.status AS status, e.current_page AS current_page '
      'FROM shelf_entries e JOIN books b ON b.id = e.book_id '
      'ORDER BY e.rowid ASC',
    );
    return rows.map(_shelfFromRow).toList();
  }

  @override
  Future<ShelfBook?> getEntry(String bookId) async {
    final row = _entryRow(bookId);
    return row == null ? null : _shelfFromRow(row);
  }

  @override
  Future<bool> addBook(Book book) async {
    if (_entryRow(book.id) != null) return false;
    _db.execute(
      'INSERT OR REPLACE INTO books ($bookInsertColumns) '
      'VALUES (${List.filled(bookInsertValues(book).length, '?').join(', ')})',
      bookInsertValues(book),
    );
    _db.execute(
      'INSERT INTO shelf_entries (book_id, status, current_page) VALUES (?, ?, ?)',
      [book.id, ReadingStatus.wantToRead.name, 0],
    );
    return true;
  }

  @override
  Future<bool> updateStatus(String bookId, ReadingStatus status) async {
    final row = _entryRow(bookId);
    if (row == null) return false;
    final current = _shelfFromRow(row);
    if (current.status == status) return false;
    final next = current.withStatus(status);
    _db.execute(
      'UPDATE shelf_entries SET status = ?, current_page = ? WHERE book_id = ?',
      [next.status.name, next.currentPage, bookId],
    );
    return true;
  }

  @override
  Future<bool> updateProgress(String bookId, int page) async {
    final row = _entryRow(bookId);
    if (row == null) return false;
    final current = _shelfFromRow(row);
    final next = current.withProgress(page);
    if (next.currentPage == current.currentPage) return false;
    _db.execute('UPDATE shelf_entries SET current_page = ? WHERE book_id = ?', [
      next.currentPage,
      bookId,
    ]);
    return true;
  }

  @override
  Future<bool> updateBookCover(String bookId, String coverUrl) async {
    final row = _entryRow(bookId);
    if (row == null) return false;
    final current = row['cover_url'] as String;
    if (current == coverUrl) return false;
    _db.execute('UPDATE books SET cover_url = ? WHERE id = ?', [
      coverUrl,
      bookId,
    ]);
    return true;
  }

  @override
  Future<bool> updateBookAcquisition({
    required String bookId,
    required String source,
    required double? price,
    required String currency,
    required DateTime? acquiredDate,
  }) async {
    if (_entryRow(bookId) == null) return false;
    _db.execute(
      'UPDATE books SET source = ?, price = ?, currency = ?, acquired_date = ? '
      'WHERE id = ?',
      [
        source,
        price,
        currency,
        acquiredDate == null
            ? null
            : '${acquiredDate.year.toString().padLeft(4, '0')}-'
                  '${acquiredDate.month.toString().padLeft(2, '0')}-'
                  '${acquiredDate.day.toString().padLeft(2, '0')}',
        bookId,
      ],
    );
    return true;
  }

  @override
  Future<bool> updateTotalPages(String bookId, int totalPages) async {
    if (totalPages < 1 || _entryRow(bookId) == null) return false;
    _db.execute('UPDATE books SET total_pages = ? WHERE id = ?', [
      totalPages,
      bookId,
    ]);
    _db.execute(
      "UPDATE shelf_entries SET current_page = CASE status "
      "WHEN 'finished' THEN ? ELSE MIN(current_page, ?) END WHERE book_id = ?",
      [totalPages, totalPages, bookId],
    );
    return true;
  }

  @override
  Future<bool> updateGenres(String bookId, List<String> genres) async {
    if (_entryRow(bookId) == null) return false;
    _db.execute('UPDATE books SET genres = ? WHERE id = ?', [
      jsonEncode(genres),
      bookId,
    ]);
    return true;
  }

  @override
  Future<bool> removeBook(String bookId) async {
    final row = _entryRow(bookId);
    if (row == null) return false;
    _db.execute('DELETE FROM books WHERE id = ?', [bookId]);
    return true;
  }
}
