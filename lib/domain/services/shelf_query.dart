/// Local-library search, filtering and sorting for the Shelf screen.
///
/// Deliberately **not** Google Books search: this queries the reader's own
/// saved books, offline, over the in-memory shelf the application state
/// already holds. The two are never conflated.
///
/// Pure functions over [ShelfBook], so ordering is deterministic and the whole
/// thing is testable without a widget or a database.
library;

import '../models/reading_status.dart';
import '../models/shelf_book.dart';

/// Which slice of the library the shelf screen is showing.
enum ShelfFilter {
  all('All'),
  wantToRead('Want to Read'),
  reading('Reading'),
  finished('Finished');

  const ShelfFilter(this.label);

  final String label;

  bool matches(ShelfBook book) => switch (this) {
    ShelfFilter.all => true,
    ShelfFilter.wantToRead => book.status == ReadingStatus.wantToRead,
    ShelfFilter.reading => book.status == ReadingStatus.reading,
    ShelfFilter.finished => book.status == ReadingStatus.finished,
  };

  /// Count of books in this slice of [library], shown as a badge on the tab.
  int countIn(List<ShelfBook> library) => library.where(matches).length;
}

/// How the shelf is ordered.
enum ShelfSort {
  recentlyAdded('Recently Added'),
  recentlyRead('Recently Read'),
  titleAsc('Title A–Z'),
  authorAsc('Author A–Z'),
  progressDesc('Progress'),
  recentlyFinished('Recently Finished');

  const ShelfSort(this.label);

  final String label;

  /// Orders [books] by this rule.
  ///
  /// Every comparator ends in a title/id tiebreak so the order is total: two
  /// books with the same key never swap places between builds, which is what
  /// stops the grid from shuffling when the reader scrolls.
  List<ShelfBook> apply(
    List<ShelfBook> books, {

    /// Last-read instant per book id, for [ShelfSort.recentlyRead].
    Map<String, DateTime?> lastReadByBookId = const {},

    /// Finishing order per book id (most recent first), for
    /// [ShelfSort.recentlyFinished].
    Map<String, DateTime> finishedAtByBookId = const {},
  }) {
    final sorted = List<ShelfBook>.of(books);
    sorted.sort((a, b) {
      final byRule = switch (this) {
        ShelfSort.recentlyAdded => _byTitle(a, b),
        ShelfSort.recentlyRead => _byRecency(
          lastReadByBookId[a.id],
          lastReadByBookId[b.id],
          // A book never opened sorts last rather than first.
          descending: true,
        ),
        ShelfSort.titleAsc => _compareText(a.title, b.title),
        ShelfSort.authorAsc => _compareText(a.author, b.author),
        ShelfSort.progressDesc => _byProgress(a, b),
        ShelfSort.recentlyFinished => _byRecency(
          finishedAtByBookId[a.id],
          finishedAtByBookId[b.id],
          descending: true,
        ),
      };
      if (byRule != 0) return byRule;
      return _byTitle(a, b);
    });
    return sorted;
  }

  /// Title order, falling back to id.
  ///
  /// The id tiebreak is what makes the order *total*. Two different books can
  /// share a title — different editions, or the same book added twice — and
  /// `List.sort` is not a stable sort, so without a final discriminator those
  /// two could swap places between rebuilds and make the grid visibly shuffle
  /// while the reader scrolls. The comparator returning 0 for them was the gap.
  static int _byTitle(ShelfBook a, ShelfBook b) {
    final byTitle = _compareText(a.title, b.title);
    if (byTitle != 0) return byTitle;
    return a.id.compareTo(b.id);
  }

  /// Case-insensitive text order, with a tiebreak on the raw string so two
  /// titles differing only in case still have a defined order.
  static int _compareText(String a, String b) {
    final byFolded = a.toLowerCase().compareTo(b.toLowerCase());
    if (byFolded != 0) return byFolded;
    return a.compareTo(b);
  }

  /// Most recent first; `null` always sorts last.
  static int _byRecency(DateTime? a, DateTime? b, {required bool descending}) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return descending ? b.compareTo(a) : a.compareTo(b);
  }

  /// Furthest along first. Books with an unknown page count cannot have a
  /// meaningful progress, so they sort last instead of appearing at 0%.
  static int _byProgress(ShelfBook a, ShelfBook b) {
    final byRank = _knownLengthRank(b).compareTo(_knownLengthRank(a));
    if (byRank != 0) return byRank;
    return b.progressPercent.compareTo(a.progressPercent);
  }

  /// Books with a real page count rank ahead of books whose length is unknown,
  /// so "sort by progress" is not dominated by unmeasurable books.
  static int _knownLengthRank(ShelfBook book) =>
      (book.totalPages ?? 0) > 0 ? 1 : 0;
}

/// Search, filter and sort the reader's own library.
///
/// [query] matches title and author, case-insensitively, as a **substring**.
/// The terms are ANDed: every whitespace-separated term must match somewhere, so
/// extra words narrow the result rather than being ignored. Substring rather
/// than word-start matching is deliberate — it means a partial title such as
/// "habit" still finds *Atomic Habits*, and a partial author still matches.
///
/// Note: this is the reader's *own* library. It never queries Google Books.
class ShelfQuery {
  /// Free-text query over title and author. Empty means no text filter.
  final String query;

  final ShelfFilter filter;
  final ShelfSort sort;

  const ShelfQuery({
    this.query = '',
    this.filter = ShelfFilter.all,
    this.sort = ShelfSort.recentlyAdded,
  });

  ShelfQuery copyWith({String? query, ShelfFilter? filter, ShelfSort? sort}) =>
      ShelfQuery(
        query: query ?? this.query,
        filter: filter ?? this.filter,
        sort: sort ?? this.sort,
      );

  bool get hasQuery => query.trim().isNotEmpty;

  /// Applies everything, in order: text match, then filter, then sort.
  List<ShelfBook> apply(
    List<ShelfBook> library, {
    Map<String, DateTime?> lastReadByBookId = const {},
    Map<String, DateTime> finishedAtByBookId = const {},
  }) {
    final filtered = library
        .where((book) => filter.matches(book))
        .where((book) => _matchesQuery(book))
        .toList();
    return sort.apply(
      filtered,
      lastReadByBookId: lastReadByBookId,
      finishedAtByBookId: finishedAtByBookId,
    );
  }

  bool _matchesQuery(ShelfBook book) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    // Every whitespace-separated term must match somewhere, so extra words
    // narrow the result rather than being ignored.
    final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return terms.every((term) => _matchesTerm(book, term));
  }

  bool _matchesTerm(ShelfBook book, String term) =>
      book.title.toLowerCase().contains(term) ||
      book.author.toLowerCase().contains(term);

  @override
  bool operator ==(Object other) =>
      other is ShelfQuery &&
      other.query == query &&
      other.filter == filter &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(query, filter, sort);
}

/// Counters shown above the shelf grid.
///
/// Every field is a count over the real library; none is estimated.
class ShelfSummary {
  final int total;
  final int reading;
  final int wantToRead;
  final int finished;

  const ShelfSummary({
    this.total = 0,
    this.reading = 0,
    this.wantToRead = 0,
    this.finished = 0,
  });

  static const ShelfSummary empty = ShelfSummary();

  static ShelfSummary of(List<ShelfBook> library) => ShelfSummary(
    total: library.length,
    reading: library.where((b) => b.isReading).length,
    wantToRead: library.where((b) => b.isWantToRead).length,
    finished: library.where((b) => b.isFinished).length,
  );

  bool get isEmpty => total == 0;
}
