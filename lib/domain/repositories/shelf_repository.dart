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

  /// Replaces only a stale catalogue cover URL; reader progress and content
  /// remain untouched. Returns false if the book is no longer on the shelf.
  Future<bool> updateBookCover(String bookId, String coverUrl);

  /// Stores reader-owned acquisition details for a shelved book.
  Future<bool> updateBookAcquisition({
    required String bookId,
    required String source,
    required double? price,
    required String currency,
    required DateTime? acquiredDate,
  });

  /// Stores a positive page count and clamps the saved progress to it.
  Future<bool> updateTotalPages(String bookId, int totalPages);

  /// Replaces the genres a shelved book is filed under.
  Future<bool> updateGenres(String bookId, List<String> genres);

  /// Removes a book from the library. Returns `false` when absent.
  Future<bool> removeBook(String bookId);
}
