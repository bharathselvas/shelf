/// Derived reading statistics.
///
/// These are **read models**, not stored state: every value here is computed
/// from persisted [ReadingSession]s and the shelf, so a statistic can never
/// drift away from the sessions it summarises. There is deliberately no
/// "pages read so far" column anywhere in the schema.
///
/// Because a day is a *local* concept (a 23:40 session belongs to that evening,
/// not to the next UTC day), day grouping is done against a supplied
/// [LocalDay] key rather than by truncating a UTC timestamp.
library;

import 'book.dart';
import 'reading_session.dart';

/// A calendar day in the reader's own timezone, with the aggregation the
/// analytics screens need.
///
/// Immutable and derived: [pagesRead] and [readingDuration] always come from
/// the sessions themselves, never from a stored counter.
class DailyReadingActivity {
  /// Local midnight of the day this describes.
  final DateTime date;

  final int sessionCount;
  final int pagesRead;
  final Duration readingDuration;

  /// Distinct books read on this day, in first-seen order.
  final List<String> bookIds;

  /// The most recent session end instant on the day (UTC).
  final DateTime? lastReadAt;

  const DailyReadingActivity({
    required this.date,
    this.sessionCount = 0,
    this.pagesRead = 0,
    this.readingDuration = Duration.zero,
    this.bookIds = const [],
    this.lastReadAt,
  });

  /// A day with no reading at all. Distinct from "no day exists".
  static DailyReadingActivity empty(DateTime date) =>
      DailyReadingActivity(date: date);

  bool get isEmpty => sessionCount == 0;

  double get averagePagesPerSession =>
      sessionCount == 0 ? 0 : pagesRead / sessionCount;

  Duration get averageSessionDuration =>
      sessionCount == 0 ? Duration.zero : readingDuration ~/ sessionCount;

  /// Stable key for map lookups: local date at midnight.
  String get key => localDayKey(date);

  DailyReadingActivity copyWith({
    int? sessionCount,
    int? pagesRead,
    Duration? readingDuration,
    List<String>? bookIds,
    DateTime? lastReadAt,
  }) => DailyReadingActivity(
    date: date,
    sessionCount: sessionCount ?? this.sessionCount,
    pagesRead: pagesRead ?? this.pagesRead,
    readingDuration: readingDuration ?? this.readingDuration,
    bookIds: bookIds ?? this.bookIds,
    lastReadAt: lastReadAt ?? this.lastReadAt,
  );

  @override
  bool operator ==(Object other) =>
      other is DailyReadingActivity &&
      other.key == key &&
      other.sessionCount == sessionCount &&
      other.pagesRead == pagesRead &&
      other.readingDuration == readingDuration &&
      other.lastReadAt == lastReadAt &&
      _sameIds(other.bookIds, bookIds);

  @override
  int get hashCode => Object.hash(
    key,
    sessionCount,
    pagesRead,
    readingDuration,
    lastReadAt,
    Object.hashAll(bookIds),
  );

  @override
  String toString() =>
      'DailyReadingActivity($key, sessions: $sessionCount, pages: $pagesRead, '
      'time: ${readingDuration.inMinutes}m)';
}

bool _sameIds(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Per-book reading totals over some range.
class BookReadingStats {
  final String bookId;
  final int sessionCount;
  final int pagesRead;
  final Duration readingDuration;

  /// When this book was last read in the range (UTC), or `null` if never.
  final DateTime? lastReadAt;

  const BookReadingStats({
    required this.bookId,
    this.sessionCount = 0,
    this.pagesRead = 0,
    this.readingDuration = Duration.zero,
    this.lastReadAt,
  });

  Duration get averageSessionDuration =>
      sessionCount == 0 ? Duration.zero : readingDuration ~/ sessionCount;

  double get averagePagesPerSession =>
      sessionCount == 0 ? 0 : pagesRead / sessionCount;
}

/// A month's rolling totals, for the yearly bar chart and period maths.
class MonthlyReadingStats {
  /// First day of the month, local midnight.
  final DateTime month;

  final int pagesRead;
  final int sessionCount;
  final Duration readingDuration;

  const MonthlyReadingStats({
    required this.month,
    this.pagesRead = 0,
    this.sessionCount = 0,
    this.readingDuration = Duration.zero,
  });

  int get year => month.year;
  int get monthNumber => month.month;
}

/// Totals over an arbitrary session range, computed by a single `SUM`/`COUNT`
/// in storage rather than by loading rows into Dart.
///
/// Exists so no screen has to fake a total by counting a truncated page of
/// results. "1,000 sessions" must mean 1,000, not "however many fit in the last
/// 200 rows we happened to load".
class SessionTotals {
  final int sessionCount;
  final int pagesRead;
  final Duration readingDuration;

  /// Distinct books with at least one session counted here. For a whole-library
  /// total this is every book ever read; for a range it is that range's books.
  final int booksRead;

  const SessionTotals({
    this.sessionCount = 0,
    this.pagesRead = 0,
    this.readingDuration = Duration.zero,
    this.booksRead = 0,
  });

  static const SessionTotals empty = SessionTotals();

  bool get isEmpty => sessionCount == 0;

  @override
  bool operator ==(Object other) =>
      other is SessionTotals &&
      other.sessionCount == sessionCount &&
      other.pagesRead == pagesRead &&
      other.readingDuration == readingDuration &&
      other.booksRead == booksRead;

  @override
  int get hashCode => Object.hash(
    sessionCount,
    pagesRead,
    readingDuration,
    booksRead,
  );

  @override
  String toString() =>
      'SessionTotals(sessions: $sessionCount, pages: $pagesRead, '
      'time: ${readingDuration.inMinutes}m, books: $booksRead)';
}

/// The aggregate a period summary shows: counts, durations and their averages.
class ReadingSummary {
  final int sessionCount;
  final int pagesRead;
  final Duration readingDuration;

  /// Distinct books read in the range.
  final int booksRead;

  /// Distinct days on which reading happened in the range.
  final int activeDays;

  const ReadingSummary({
    this.sessionCount = 0,
    this.pagesRead = 0,
    this.readingDuration = Duration.zero,
    this.booksRead = 0,
    this.activeDays = 0,
  });

  static const ReadingSummary empty = ReadingSummary();

  bool get isEmpty => sessionCount == 0;

  Duration get averageSessionDuration =>
      sessionCount == 0 ? Duration.zero : readingDuration ~/ sessionCount;

  double get averagePagesPerSession =>
      sessionCount == 0 ? 0 : pagesRead / sessionCount;

  /// Mean pages per *day that had reading*, not per calendar day — an average
  /// diluted by 30 empty days would understate every session.
  double get averagePagesPerActiveDay =>
      activeDays == 0 ? 0 : pagesRead / activeDays;
}

/// A point on the reading-pace series: one bucket of pages, with the label the
/// chart shows under it.
class PacePoint {
  final DateTime bucketStart;
  final int pagesRead;

  /// Pre-formatted axis label (e.g. `Oct 8`, `Oct`).
  final String label;

  const PacePoint({
    required this.bucketStart,
    required this.pagesRead,
    required this.label,
  });
}

/// Everything the Analytics screen renders for one selected period.
///
/// Built by [ReadingAnalytics.build] from sessions and the shelf, so switching
/// period genuinely changes every number on screen. When there is no reading
/// activity the fields are zeros and [hasActivity] is false, and the UI says
/// so rather than substituting sample data.
class ReadingAnalytics {
  final List<ReadingSession> sessions;

  /// The sessions grouped into local calendar days, ascending by date.
  final List<DailyReadingActivity> daily;

  final List<BookReadingStats> perBook;
  final List<MonthlyReadingStats> monthly;

  /// Books finished inside the range, counted from the shelf.
  final int booksFinished;

  /// The range this snapshot covers, local bounds.
  final DateTime from;
  final DateTime to;

  const ReadingAnalytics({
    required this.sessions,
    required this.daily,
    required this.perBook,
    required this.monthly,
    required this.booksFinished,
    required this.from,
    required this.to,
  });

  /// An empty snapshot, used before any data is loaded and whenever the reader
  /// genuinely has no sessions in range.
  factory ReadingAnalytics.empty({DateTime? now}) {
    final reference = now ?? DateTime.now();
    final day = localDayFloor(reference);
    return ReadingAnalytics(
      sessions: const [],
      daily: const [],
      perBook: const [],
      monthly: const [],
      booksFinished: 0,
      from: day,
      to: day,
    );
  }

  /// The period's headline figures.
  ReadingSummary get summary => ReadingSummary(
    sessionCount: sessions.length,
    pagesRead: sessions.fold(0, (sum, s) => sum + s.pagesRead),
    readingDuration: sessions.fold(
      Duration.zero,
      (sum, s) => sum + s.duration,
    ),
    booksRead: perBook.length,
    activeDays: daily.where((d) => !d.isEmpty).length,
  );

  /// All-time figures over every session ever recorded.
  ReadingSummary get allTime => ReadingSummary(
    sessionCount: sessions.length,
    pagesRead: sessions.fold(0, (sum, s) => sum + s.pagesRead),
    readingDuration: sessions.fold(
      Duration.zero,
      (sum, s) => sum + s.duration,
    ),
    booksRead: perBook.length,
    activeDays: daily.where((d) => !d.isEmpty).length,
  );

  /// False when there is genuinely nothing to show for this period.
  bool get hasActivity => sessions.isNotEmpty;

  /// The busiest day in range, or `null` when nothing was read.
  DailyReadingActivity? get bestDay {
    if (daily.isEmpty) return null;
    DailyReadingActivity? best;
    for (final day in daily) {
      if (day.isEmpty) continue;
      if (best == null ||
          day.pagesRead > best.pagesRead ||
          (day.pagesRead == best.pagesRead &&
              day.readingDuration > best.readingDuration)) {
        best = day;
      }
    }
    return best;
  }

  /// The hour of day with the most reading sessions, as [ReadingSession]
  /// start times are grouped into 24 buckets in the local zone.
  ///
  /// Returns `null` unless there is enough activity to be meaningful.
  int? get mostActiveHour {
    if (sessions.length < 3) return null;
    final buckets = List<int>.filled(24, 0);
    for (final session in sessions) {
      buckets[session.startedAt.toLocal().hour]++;
    }
    var bestHour = 0;
    for (var h = 1; h < 24; h++) {
      if (buckets[h] > buckets[bestHour]) bestHour = h;
    }
    // A flat histogram (every session at a different hour) is not a pattern.
    if (buckets[bestHour] < 2) return null;
    return bestHour;
  }

  /// The most-read book in range, or `null` when nothing was read.
  String? get mostReadBookId {
    if (perBook.isEmpty) return null;
    BookReadingStats? best;
    for (final entry in perBook) {
      if (best == null || entry.pagesRead > best.pagesRead) best = entry;
    }
    return best?.bookId;
  }

  /// The author whose books have been read most in range, derived from the
  /// shelf's own metadata. `null` when the shelf cannot answer.
  String? mostReadAuthorOf(Map<String, Book> booksById) {
    final totals = <String, int>{};
    for (final entry in perBook) {
      final book = booksById[entry.bookId];
      if (book == null || book.author.isEmpty) continue;
      totals[book.author] = (totals[book.author] ?? 0) + entry.pagesRead;
    }
    if (totals.isEmpty) return null;
    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // Needs real evidence, not one session.
    if (ranked.length < 2 && ranked.first.value < 10) return null;
    return ranked.first.key;
  }
}

/// Local-midnight day keys.
///
/// Every date comparison in the app goes through these so a session recorded
/// late at night is filed under the day the reader actually read, regardless of
/// the device's UTC offset.
String localDayKey(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-'
    '${local.month.toString().padLeft(2, '0')}-'
    '${local.day.toString().padLeft(2, '0')}';

/// Local midnight for the day containing [local].
DateTime localDayFloor(DateTime local) => DateTime(local.year, local.month, local.day);

/// Local midnight of the day before [local]'s day.
DateTime localDayBefore(DateTime local) => DateTime(
  local.year,
  local.month,
  local.day,
).subtract(const Duration(days: 1));

/// The local day containing [instant], converted from UTC.
DateTime localDayOfInstant(DateTime instant) {
  final local = instant.toLocal();
  return DateTime(local.year, local.month, local.day);
}