import '../../domain/models/book.dart';
import '../../domain/models/book_extras.dart';
import '../../domain/models/reading_session.dart';
import '../../domain/models/shelf_book.dart';

/// The reader's own content for one book: notes, bookmarks, quotes, rating.
///
/// A per-book snapshot rather than four separate loads, so Book Details renders
/// one coherent block and one reload covers all four. Assembled by the
/// application layer; the repositories answer the queries, and nothing here
/// knows about storage.
class BookContent {
  final String bookId;

  final List<Note> notes;
  final List<Bookmark> bookmarks;
  final List<Quote> quotes;
  final Review? review;

  const BookContent({
    required this.bookId,
    this.notes = const [],
    this.bookmarks = const [],
    this.quotes = const [],
    this.review,
  });

  static const BookContent empty = BookContent(bookId: '');

  bool get hasNotes => notes.isNotEmpty;
  bool get hasBookmarks => bookmarks.isNotEmpty;
  bool get hasQuotes => quotes.isNotEmpty;
  bool get hasReview => review != null;

  /// Total count of reader-generated items, for the summary line.
  int get itemCount =>
      notes.length + bookmarks.length + quotes.length + (hasReview ? 1 : 0);

  bool get isEmpty => itemCount == 0;
}

/// Aggregated library-wide reading totals across a book's whole history.
///
/// Derived on demand from the session repository, so it cannot go stale after
/// a session is edited or deleted.
class BookReadingHistory {
  final String bookId;
  final List<ReadingSession> sessions;

  const BookReadingHistory({required this.bookId, required this.sessions});

  static const BookReadingHistory none = BookContentHistoryEmpty.book;

  int get sessionCount => sessions.length;
  int get pagesRead => sessions.fold(0, (sum, s) => sum + s.pagesRead);
  Duration get totalTime => sessions.fold(
    Duration.zero,
    (sum, s) => sum + s.duration,
  );
  bool get isEmpty => sessions.isEmpty;

  Duration get averageSession =>
      sessionCount == 0 ? Duration.zero : totalTime ~/ sessionCount;

  double get averagePagesPerSession =>
      sessionCount == 0 ? 0 : pagesRead / sessionCount;

  /// When this book was last read, or `null` if never.
  ///
  /// Computed from the sessions themselves rather than read off `sessions.first`:
  /// this class is publicly constructible, so relying on the caller having
  /// sorted newest-first would report the *oldest* session as the last one
  /// whenever they did not.
  DateTime? get lastReadAt {
    DateTime? latest;
    for (final session in sessions) {
      if (latest == null || session.endedAt.isAfter(latest)) {
        latest = session.endedAt;
      }
    }
    return latest;
  }
}

/// Sentinel for the zero-book case, kept separate so the empty snapshot is a
/// single const instance rather than a fresh allocation per call.
abstract final class BookContentHistoryEmpty {
  static const BookReadingHistory book = BookReadingHistory(
    bookId: '',
    sessions: [],
  );
}

/// The book metadata lookups the insights layer needs, without exposing the
/// library list itself to callers that only want a map.
Map<String, Book> booksByIdOf(List<ShelfBook> library) => {
  for (final entry in library) entry.id: entry.book,
};