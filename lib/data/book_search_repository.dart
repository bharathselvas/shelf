import '../domain/models/book.dart';
import '../domain/repositories/book_repository.dart';
import '../domain/repositories/book_search_key.dart';
import 'google_books/google_books_book_repository.dart';
import 'open_library/open_library_book_repository.dart';

/// Searches Open Library, or Google Books once the reader adds their own key.
///
/// Lookups by id go to whichever catalogue the book came from, so books already
/// on the shelf keep working after a key is added or removed.
class BookSearchRepository implements BookRepository, ApiKeyConfigurable {
  BookSearchRepository({
    GoogleBooksBookRepository? google,
    OpenLibraryBookRepository? openLibrary,
  }) : _google = google ?? GoogleBooksBookRepository(),
       _openLibrary = openLibrary ?? OpenLibraryBookRepository();

  final GoogleBooksBookRepository _google;
  final OpenLibraryBookRepository _openLibrary;
  bool _hasKey = false;

  @override
  set userApiKey(String key) {
    _hasKey = key.trim().isNotEmpty;
    _google.userApiKey = key;
  }

  @override
  Future<ApiKeyCheck> validateApiKey(String key) => _google.validateApiKey(key);

  @override
  Future<List<Book>> searchBooks(String query) =>
      _hasKey ? _google.searchBooks(query) : _openLibrary.searchBooks(query);

  @override
  Future<Book?> getBook(String id) => OpenLibraryBookRepository.ownsId(id)
      ? _openLibrary.getBook(id)
      : _google.getBook(id);

  @override
  Future<List<Book>> getCatalogue() async => const [];
}
