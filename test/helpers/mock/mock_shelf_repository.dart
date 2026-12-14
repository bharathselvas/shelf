import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/repositories/shelf_repository.dart';

/// In-memory [ShelfRepository].
///
/// Holds [ShelfBook] values (immutable: every mutation replaces the entry),
/// so status/progress invariants from the domain always hold. Nothing
/// survives a restart — persistence arrives with a later phase.
class MockShelfRepository implements ShelfRepository {
  final List<ShelfBook> _library;

  MockShelfRepository({List<ShelfBook>? seed})
    : _library = seed ?? <ShelfBook>[];

  ShelfBook? _entry(String bookId) {
    for (final entry in _library) {
      if (entry.id == bookId) return entry;
    }
    return null;
  }

  @override
  Future<List<ShelfBook>> getShelf() async => List.unmodifiable(_library);

  @override
  Future<ShelfBook?> getEntry(String bookId) async => _entry(bookId);

  @override
  Future<bool> addBook(Book book) async {
    if (_entry(book.id) != null) return false;
    _library.add(ShelfBook(book: book.copy()));
    return true;
  }

  @override
  Future<bool> updateStatus(String bookId, ReadingStatus status) async {
    final index = _library.indexWhere((e) => e.id == bookId);
    if (index == -1) return false;
    final current = _library[index];
    if (current.status == status) return false;
    _library[index] = current.withStatus(status);
    return true;
  }

  @override
  Future<bool> updateProgress(String bookId, int page) async {
    final index = _library.indexWhere((e) => e.id == bookId);
    if (index == -1) return false;
    final current = _library[index];
    final next = current.withProgress(page);
    if (next.currentPage == current.currentPage) return false;
    _library[index] = next;
    return true;
  }

  @override
  Future<bool> updateBookCover(String bookId, String coverUrl) async {
    final index = _library.indexWhere((entry) => entry.id == bookId);
    if (index == -1) return false;
    final current = _library[index];
    if (current.book.coverUrl == coverUrl) return false;
    _library[index] = ShelfBook(
      book: current.book.withCoverUrl(coverUrl),
      status: current.status,
      currentPage: current.currentPage,
    );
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
    final index = _library.indexWhere((entry) => entry.id == bookId);
    if (index == -1) return false;
    final current = _library[index];
    _library[index] = ShelfBook(
      book: current.book.withAcquisitionDetails(
        source: source,
        price: price,
        currency: currency,
        acquiredDate: acquiredDate,
      ),
      status: current.status,
      currentPage: current.currentPage,
    );
    return true;
  }

  @override
  Future<bool> updateTotalPages(String bookId, int totalPages) async {
    final index = _library.indexWhere((entry) => entry.id == bookId);
    if (index == -1 || totalPages < 1) return false;
    final current = _library[index];
    _library[index] = ShelfBook(
      book: current.book.withTotalPages(totalPages),
      status: current.status,
      currentPage: current.isFinished ? totalPages : current.currentPage,
    );
    return true;
  }

  @override
  Future<bool> updateGenres(String bookId, List<String> genres) async {
    final index = _library.indexWhere((entry) => entry.id == bookId);
    if (index == -1) return false;
    final current = _library[index];
    _library[index] = ShelfBook(
      book: current.book.withGenres(genres),
      status: current.status,
      currentPage: current.currentPage,
    );
    return true;
  }

  @override
  Future<bool> removeBook(String bookId) async {
    final before = _library.length;
    _library.removeWhere((e) => e.id == bookId);
    return _library.length != before;
  }
}
