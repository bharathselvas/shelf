/// The single reading session currently in progress, if any.
///
/// This is the *live* half of the session model: it records only what was
/// true when the reader pressed start. It deliberately holds no copy of the
/// book's current page — `currentPage` stays authoritative on the
/// [ShelfBook], so there is exactly one source of truth for where the reader
/// is, and this class can never disagree with it.
///
/// A session is closed into an immutable `ReadingSession` (and persisted)
/// only when the reader ends it, or when the book finishes under it.
class ActiveReadingSession {
  /// The book being read.
  final String bookId;

  /// When the reader pressed start, in UTC.
  final DateTime startedAt;

  /// The book's page at the moment the session started.
  final int startPage;

  const ActiveReadingSession({
    required this.bookId,
    required this.startedAt,
    required this.startPage,
  });

  /// Pages read so far, given the book's live [currentPage].
  ///
  /// Floor-bounded at zero so moving the stepper backwards during a session
  /// reports `0` rather than a negative number the reader never achieved.
  int pagesReadSoFar(int currentPage) {
    final delta = currentPage - startPage;
    return delta < 0 ? 0 : delta;
  }

  /// Wall-clock time since the session started, as of [now].
  Duration elapsed(DateTime now) {
    final delta = now.difference(startedAt);
    return delta.isNegative ? Duration.zero : delta;
  }
}
