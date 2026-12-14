/// A completed reading session: REAL reading activity on one shelf book.
///
/// Pure domain value: no Flutter or storage imports.
///
/// Invariants (validated in the constructor — an invalid session can never
/// be constructed, so it can never be persisted or shown as history):
///
/// * `startedAt` must be strictly before `endedAt`.
/// * `startPage` and `endPage` must be non-negative.
/// * `endPage` must be >= `startPage`.
///
/// Derived values are getters, never stored state:
/// * [pagesRead] = `endPage - startPage`
/// * [duration] = `endedAt - startedAt`
///
/// History is historical: a completed session must not change when the
/// book's current page changes later.
class ReadingSession {
  final String id;
  final String bookId;
  final DateTime startedAt;
  final DateTime endedAt;
  final int startPage;
  final int endPage;

  ReadingSession({
    required this.id,
    required this.bookId,
    required this.startedAt,
    required this.endedAt,
    required this.startPage,
    required this.endPage,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Session id must be non-empty.');
    }
    if (bookId.trim().isEmpty) {
      throw ArgumentError.value(
        bookId,
        'bookId',
        'Session bookId must be non-empty.',
      );
    }
    if (!endedAt.isAfter(startedAt)) {
      throw ArgumentError(
        'A reading session must start before it ends (startedAt < endedAt).',
      );
    }
    if (startPage < 0) {
      throw ArgumentError.value(startPage, 'startPage', 'Must be >= 0.');
    }
    if (endPage < 0) {
      throw ArgumentError.value(endPage, 'endPage', 'Must be >= 0.');
    }
    if (endPage < startPage) {
      throw ArgumentError(
        'endPage ($endPage) must be >= startPage ($startPage).',
      );
    }
  }

  /// Pages read during the session. Always >= 0; never negative.
  int get pagesRead => endPage - startPage;

  /// How long the session lasted. Always a positive duration.
  Duration get duration => endedAt.difference(startedAt);

  /// The same session with edited fields, keeping its id and creation instant.
  ///
  /// Goes through the constructor, so every invariant above is re-checked: an
  /// edit that would produce an end before the start, or pages moving backwards,
  /// throws instead of being persisted. [pagesRead] and [duration] follow the
  /// new fields automatically, so a stored session can never carry a total that
  /// disagrees with its own page range.
  ReadingSession copyWith({
    DateTime? startedAt,
    DateTime? endedAt,
    int? startPage,
    int? endPage,
  }) => ReadingSession(
    id: id,
    bookId: bookId,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    startPage: startPage ?? this.startPage,
    endPage: endPage ?? this.endPage,
  );

  @override
  bool operator ==(Object other) =>
      other is ReadingSession &&
      other.id == id &&
      other.bookId == bookId &&
      other.startedAt.isAtSameMomentAs(startedAt) &&
      other.endedAt.isAtSameMomentAs(endedAt) &&
      other.startPage == startPage &&
      other.endPage == endPage;

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    startedAt.toUtc(),
    endedAt.toUtc(),
    startPage,
    endPage,
  );

  @override
  String toString() =>
      'ReadingSession($id, book: $bookId, pages: $startPage->$endPage, '
      '${duration.inMinutes}m)';
}
