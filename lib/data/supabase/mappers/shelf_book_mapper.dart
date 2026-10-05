import '../../../domain/models/book.dart';
import '../../../domain/models/reading_status.dart';
import '../../../domain/models/shelf_book.dart';
import '../supabase_repository_error.dart';
import 'book_mapper.dart';

/// Translates `user_books` rows (with their embedded `books` row) into
/// [ShelfBook] values, and domain statuses back into the `reading_status`
/// enum.
///
/// ```text
/// user_books.status       -> ShelfBook.status
/// user_books.current_page -> ShelfBook.currentPage
/// books.*                 -> ShelfBook.book  (via BookMapper)
/// ```
///
/// `user_books.page_count` is deliberately *not* read for the page count.
/// [ShelfBook.totalPages] is defined by the domain as a property of the book
/// ([Book.totalPages]), so the catalogue row is the only correct source; the
/// `user_books` copy exists solely for the database CHECK constraint and is
/// written in step with it. Reading it here would let progress math disagree
/// with the book the reader is actually looking at.
abstract final class ShelfBookMapper {
  /// Embedded resource columns. `user_books.book_id` has a foreign key to
  /// `books.id`, which is what makes this embed valid. `user_books.page_count`
  /// is left out on purpose — see the class docs.
  static const String selectColumns =
      'status, current_page, book_id, '
      'books(id, title, author, cover_url, synopsis, genres, page_count)';

  /// Builds a [ShelfBook] from a `user_books` row carrying its book.
  ///
  /// Progress invariants stay with the domain: the value is passed to the
  /// [ShelfBook] constructor, which clamps it to `0..totalPages`. The
  /// repository stores whatever the domain decided and never re-derives it.
  static ShelfBook fromRow(Map<String, dynamic> row) {
    final book = _embeddedBook(row);

    final rawStatus = row['status'];
    final status = statusFromDatabase(rawStatus);

    final currentPage = row['current_page'];
    if (currentPage is! num) {
      throw SupabaseRepositoryException(
        SupabaseFailureKind.unexpected,
        'user_books.current_page was expected to be an integer but was '
        '${currentPage.runtimeType}.',
      );
    }

    return ShelfBook(
      book: book,
      status: status,
      currentPage: currentPage.toInt(),
    );
  }

  /// Maps the `reading_status` enum to the domain enum.
  ///
  /// An unrecognised value is a schema/domain divergence and throws rather
  /// than silently defaulting to a status the reader never chose.
  static ReadingStatus statusFromDatabase(Object? raw) {
    return switch (raw) {
      'WANT_TO_READ' => ReadingStatus.wantToRead,
      'READING' => ReadingStatus.reading,
      'FINISHED' => ReadingStatus.finished,
      _ => throw SupabaseRepositoryException(
        SupabaseFailureKind.unexpected,
        'user_books.status held "$raw", which is not a reading_status value.',
      ),
    };
  }

  /// Maps the domain enum to its `reading_status` label. Explicit in both
  /// directions so no stringly-typed conversion can drift.
  static String statusToDatabase(ReadingStatus status) {
    return switch (status) {
      ReadingStatus.wantToRead => 'WANT_TO_READ',
      ReadingStatus.reading => 'READING',
      ReadingStatus.finished => 'FINISHED',
    };
  }

  /// The embedded `books` row, mapped to the domain book.
  ///
  /// A missing embed is unreachable given the foreign key plus the
  /// world-readable `books` policy, so it is reported rather than skipped:
  /// dropping the row would silently hide a shelf entry.
  static Book _embeddedBook(Map<String, dynamic> row) {
    final embedded = row['books'];
    if (embedded is Map<String, dynamic>) return BookMapper.fromRow(embedded);
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'A user_books row arrived without its embedded books row, so it cannot '
      'be mapped to a shelf entry.',
    );
  }
}