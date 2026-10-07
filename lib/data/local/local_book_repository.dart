import '../../../domain/models/book.dart';
import 'book_row_mapper.dart';
import '../../../domain/repositories/book_repository.dart';
import 'package:sqlite3/sqlite3.dart';

/// SQLite-backed [BookRepository] over the local `books` table.
///
/// In local-only mode the catalogue a reader can browse is exactly the books
/// this install knows about (their shelf, plus future provider-supplied
/// metadata). Adding brand-new books from a catalogue is deferred to the
/// provider phase; the composition root supplies the dev catalogue for
/// exercises in that flow.
class LocalBookRepository implements BookRepository {
  LocalBookRepository(this._db);

  final Database _db;

  @override
  Future<List<Book>> getCatalogue() async {
    final rows = _db.select('SELECT * FROM books ORDER BY title ASC');
    return rows.map(bookFromRow).toList();
  }

  @override
  Future<List<Book>> searchBooks(String query) async {
    final rows = _db.select('SELECT * FROM books ORDER BY title ASC');
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return rows.map(bookFromRow).toList();
    return rows
        .map(bookFromRow)
        .where(
          (b) =>
              b.title.toLowerCase().contains(q) ||
              b.author.toLowerCase().contains(q) ||
              b.genres.any((g) => g.toLowerCase().contains(q)),
        )
        .toList();
  }

  @override
  Future<Book?> getBook(String id) async {
    final rows = _db.select(
      'SELECT * FROM books WHERE id = ?',
      [id],
    );
    if (rows.isEmpty) return null;
    return bookFromRow(rows.first);
  }
}
