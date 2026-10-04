import '../models/book.dart';

/// Contract for reading book metadata, regardless of where it comes from.
///
/// Today this is the static catalogue; later phases bind it to Google Books
/// (search) plus a local cache (lookup) without touching callers.
abstract class BookRepository {
  /// Every book available to search.
  Future<List<Book>> getCatalogue();

  /// Catalogue entries matching [query] across title, author and genres.
  /// An empty query returns the whole catalogue.
  Future<List<Book>> searchBooks(String query);

  /// A single catalogue entry, or `null` when unknown.
  Future<Book?> getBook(String id);
}
