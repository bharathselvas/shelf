import 'book.dart';
import 'reading_status.dart';

/// The relationship between the reader and a book on their shelf.
///
/// This is the single authoritative home of the shelf invariants, so widgets
/// never re-implement them:
///
/// * `currentPage` is always clamped to `0..totalPages`.
/// * Moving to [ReadingStatus.finished] snaps progress to the full page count.
/// * Moving back to [ReadingStatus.wantToRead] resets progress to zero.
/// * A zero `totalPages` never yields NaN or Infinity from progress math.
///
/// Instances are immutable: transitions return new values.
class ShelfBook {
  final Book book;
  final ReadingStatus status;
  final int currentPage;

  ShelfBook({
    required this.book,
    this.status = ReadingStatus.wantToRead,
    int currentPage = 0,
  }) : currentPage = _clampPage(currentPage, book.totalPages);

  /// Keeps [page] within `0..totalPages`, treating a non-positive page count
  /// as `0` so progress math stays finite.
  static int _clampPage(int page, int totalPages) {
    final max = totalPages > 0 ? totalPages : 0;
    if (page < 0) return 0;
    if (page > max) return max;
    return page;
  }

  // Convenience read-throughs so presentation code rarely needs `.book`.
  String get id => book.id;
  String get title => book.title;
  String get author => book.author;
  String get coverUrl => book.coverUrl;
  String? get synopsis => book.synopsis;

  /// A defensive copy: callers must go through application operations to
  /// change shelf state, never by mutating this list.
  List<String> get genres => List.unmodifiable(book.genres);
  int get totalPages => book.totalPages;

  /// Progress in the range `0.0..1.0`. Always finite — `0` when the page
  /// count is unknown.
  double get progressPercent {
    if (totalPages <= 0) return 0;
    return (currentPage / totalPages).clamp(0.0, 1.0);
  }

  /// Progress as a whole percentage, `0..100`.
  int get progressPercentInt => (progressPercent * 100).round();

  bool get isReading => status == ReadingStatus.reading;
  bool get isFinished => status == ReadingStatus.finished;
  bool get isWantToRead => status == ReadingStatus.wantToRead;

  String get progressLabel =>
      '$currentPage of $totalPages pages ($progressPercentInt%)';

  /// Same book and status at [page], clamped by the constructor.
  ShelfBook withProgress(int page) =>
      ShelfBook(book: book, status: status, currentPage: page);

  /// Same book under [status], applying the status invariants.
  ShelfBook withStatus(ReadingStatus status) {
    return switch (status) {
      ReadingStatus.finished => ShelfBook(
        book: book,
        status: status,
        currentPage: totalPages > 0 ? totalPages : 0,
      ),
      ReadingStatus.wantToRead =>
        ShelfBook(book: book, status: status, currentPage: 0),
      ReadingStatus.reading =>
        ShelfBook(book: book, status: status, currentPage: currentPage),
    };
  }
}
