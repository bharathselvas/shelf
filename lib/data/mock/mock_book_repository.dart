import '../../domain/models/book.dart';
import '../../domain/repositories/book_repository.dart';
import 'mock_catalogue.dart';

/// In-memory [BookRepository] over the static catalogue.
///
/// Search matches title, author and genres case-insensitively; an empty
/// query returns the whole catalogue. Everything is a fresh copy, so the
/// templates are never mutated.
class MockBookRepository implements BookRepository {
  @override
  Future<List<Book>> getCatalogue() async => MockCatalogue.catalogue();

  @override
  Future<List<Book>> searchBooks(String query) async {
    final catalogue = MockCatalogue.catalogue();
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return catalogue;
    return catalogue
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
    for (final book in MockCatalogue.catalogue()) {
      if (book.id == id) return book;
    }
    return null;
  }
}
