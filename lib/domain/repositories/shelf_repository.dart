import '../models/book.dart';
import '../models/reading_status.dart';
import '../models/shelf_book.dart';

/// Contract for the reader's shelf, regardless of where it is stored.
///
/// This is data access only: it answers "what is on the shelf" and persists
/// the given transitions. Whether a transition is *allowed* (e.g. only
/// READING books can finish) is decided by the application layer above it.
abstract class ShelfRepository {
  /// The whole library.
  Future<List<ShelfBook>> getShelf();

  /// One shelf entry, or `null` when the book is not shelved.
  Future<ShelfBook?> getEntry(String bookId);

  /// Shelves [book] as WANT_TO_READ. Returns `false` (changing nothing) when
  /// the book is already on the shelf, so duplicates are impossible.
  Future<bool> addBook(Book book);

  /// Applies [status] to a shelved book, honouring the [ShelfBook]
  /// invariants. Returns `false` when the book is not shelved.
  Future<bool> updateStatus(String bookId, ReadingStatus status);

  /// Sets the current page, clamped to `0..totalPages`. Returns `false` when
  /// the book is not shelved or the value is unchanged.
  Future<bool> updateProgress(String bookId, int page);

  /// Removes a book from the library. Returns `false` when absent.
  Future<bool> removeBook(String bookId);
}
