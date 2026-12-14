/// Building [ReadingAnalytics] from raw sessions and the shelf.
///
/// Pure domain logic: no Flutter, no SQLite, no clock read. Every input is
/// passed in, which is what makes the whole analytics surface — heatmap,
/// calendar, period summaries, book-level figures, insights — testable with
/// hand-written sessions and a fixed "now".
library;

import '../models/book.dart';
import '../models/reading_activity.dart';
import '../models/reading_session.dart';
import '../models/shelf_book.dart';

/// Which window the Analytics screen is showing.
enum AnalyticsPeriod {
  today('Today'),
  week('This Week'),
  month('This Month'),
  year('This Year'),
  allTime('All Time');

  const AnalyticsPeriod(this.label);

  final String label;

  /// The local range this period covers, given the reader's current local time.
  ///
  /// [from] is inclusive local midnight; [to] is inclusive, and for
  /// non-`allTime` periods is the last instant before the next period starts —
  /// so "this month" on 8 October runs through 8 October, not through the 31st.
  ({DateTime from, DateTime to}) range(DateTime nowLocal) {
    final day = localDayFloor(nowLocal);
    return switch (this) {
      AnalyticsPeriod.today => (from: day, to: day),
      // ISO weeks start Monday.
      AnalyticsPeriod.week => (
        from: day.subtract(Duration(days: day.weekday - 1)),
        to: day,
      ),
      AnalyticsPeriod.month => (
        from: DateTime(nowLocal.year, nowLocal.month),
        to: day,
      ),
      AnalyticsPeriod.year => (from: DateTime(nowLocal.year), to: day),
      // All time has no lower bound of its own; the builder narrows it to the
      // reader's earliest session via [_effectiveAllTimeRange].
      AnalyticsPeriod.allTime => (from: DateTime(1970), to: day),
    };
  }

  /// How the pace series is bucketed: more points for shorter periods, so a
  /// week shows days and a year shows months rather than a thousand samples.
  PaceBucket get bucket {
    switch (this) {
      case AnalyticsPeriod.today:
        return PaceBucket.hours;
      case AnalyticsPeriod.week:
      case AnalyticsPeriod.month:
        return PaceBucket.days;
      case AnalyticsPeriod.year:
      case AnalyticsPeriod.allTime:
        return PaceBucket.months;
    }
  }
}

/// Bucket width for the reading-pace series.
enum PaceBucket { hours, days, months }

/// Assembles analytics read models. Stateless.
class ReadingAnalyticsBuilder {
  const ReadingAnalyticsBuilder._();

  /// Builds the snapshot for [period] from [allSessions] (the reader's entire
  /// recorded history).
  ///
  /// [allSessions] is expected to be the full history so that `allTime` and the
  /// yearly/monthly rollups can be derived from the same data; filtering to the
  /// visible window happens here. [library] supplies finished-book counts and
  /// the book/author metadata the insights need.
  static ReadingAnalytics build({
    required List<ReadingSession> allSessions,
    required List<ShelfBook> library,
    required AnalyticsPeriod period,
    required DateTime nowLocal,
  }) {
    // All-time starts at the reader's first session rather than the epoch: a
    // 1970 lower bound would make the heatmap try to draw 2,900 empty weeks.
    final range = period == AnalyticsPeriod.allTime && allSessions.isNotEmpty
        ? (
            from: localDayOfInstant(
              allSessions
                  .map((s) => s.startedAt)
                  .reduce((a, b) => a.isBefore(b) ? a : b),
            ),
            to: period.range(nowLocal).to,
          )
        : period.range(nowLocal);

    final inRange = allSessions.where((s) {
      final start = s.startedAt;
      final fromUtc = range.from.toUtc();
      // Inclusive of the whole final day.
      final toUtc = localDayFloor(range.to)
          .add(const Duration(days: 1))
          .toUtc();
      return !start.isBefore(fromUtc) && start.isBefore(toUtc);
    }).toList()..sort((a, b) => a.startedAt.compareTo(b.startedAt));

    final perBook = groupByBook(inRange);

    return ReadingAnalytics(
      sessions: inRange,
      daily: groupByDay(inRange),
      perBook: perBook,
      monthly: groupByMonth(allSessions),
      booksFinished: _finishedInPeriod(
        library: library,
        readInPeriod: perBook,
        period: period,
      ),
      from: range.from,
      to: range.to,
    );
  }

  /// Local-calendar-day totals for [sessions], ascending.
  static List<DailyReadingActivity> groupByDay(List<ReadingSession> sessions) {
    final byDay = <String, List<ReadingSession>>{};
    for (final session in sessions) {
      byDay
          .putIfAbsent(
            localDayKey(localDayOfInstant(session.startedAt)),
            () => [],
          )
          .add(session);
    }
    final keys = byDay.keys.toList()..sort();
    return keys.map((key) => _summariseDay(key, byDay[key]!)).toList();
  }

  static DailyReadingActivity _summariseDay(
    String key,
    List<ReadingSession> sessions,
  ) {
    var pages = 0;
    var seconds = 0;
    DateTime? last;
    final ids = <String>{};
    for (final session in sessions) {
      pages += session.pagesRead;
      seconds += session.duration.inSeconds;
      ids.add(session.bookId);
      if (last == null || session.endedAt.isAfter(last)) last = session.endedAt;
    }
    final parsed = DateTime.parse(key);
    return DailyReadingActivity(
      date: DateTime(parsed.year, parsed.month, parsed.day),
      sessionCount: sessions.length,
      pagesRead: pages,
      readingDuration: Duration(seconds: seconds),
      bookIds: ids.toList()..sort(),
      lastReadAt: last,
    );
  }

  /// Per-book totals for [sessions], busiest first with an id tiebreak so the
  /// order is deterministic.
  static List<BookReadingStats> groupByBook(List<ReadingSession> sessions) {
    final byBook = <String, List<ReadingSession>>{};
    for (final session in sessions) {
      byBook.putIfAbsent(session.bookId, () => []).add(session);
    }
    final stats = byBook.entries.map((entry) {
      var pages = 0;
      var seconds = 0;
      DateTime? last;
      for (final session in entry.value) {
        pages += session.pagesRead;
        seconds += session.duration.inSeconds;
        if (last == null || session.endedAt.isAfter(last)) {
          last = session.endedAt;
        }
      }
      return BookReadingStats(
        bookId: entry.key,
        sessionCount: entry.value.length,
        pagesRead: pages,
        readingDuration: Duration(seconds: seconds),
        lastReadAt: last,
      );
    }).toList();
    stats.sort((a, b) {
      final byPages = b.pagesRead.compareTo(a.pagesRead);
      return byPages != 0 ? byPages : a.bookId.compareTo(b.bookId);
    });
    return stats;
  }

  /// Calendar-month totals across *all* history, ascending, including months
  /// with no reading so a yearly chart has a real zero rather than a gap.
  static List<MonthlyReadingStats> groupByMonth(List<ReadingSession> sessions) {
    if (sessions.isEmpty) return const [];
    var minYear = sessions.first.startedAt.toLocal().year;
    var maxYear = minYear;
    final totals = <String, MonthlyReadingStats>{};
    for (final session in sessions) {
      final local = session.startedAt.toLocal();
      if (local.year < minYear) minYear = local.year;
      if (local.year > maxYear) maxYear = local.year;
      final key = '${local.year}-${local.month.toString().padLeft(2, '0')}';
      final previous = totals[key];
      totals[key] = MonthlyReadingStats(
        month: DateTime(local.year, local.month),
        pagesRead: (previous?.pagesRead ?? 0) + session.pagesRead,
        sessionCount: (previous?.sessionCount ?? 0) + 1,
        readingDuration:
            (previous?.readingDuration ?? Duration.zero) + session.duration,
      );
    }
    final dense = <MonthlyReadingStats>[];
    for (var year = minYear; year <= maxYear; year++) {
      for (var month = 1; month <= 12; month++) {
        final key = '$year-${month.toString().padLeft(2, '0')}';
        dense.add(
          totals[key] ?? MonthlyReadingStats(month: DateTime(year, month)),
        );
      }
    }
    return dense;
  }

  /// Finished books to report for the selected period.
  ///
  /// The shelf stores a book's *current* status, not the date it was finished,
  /// so a finish cannot honestly be attributed to an exact day. Rather than
  /// inventing a finish timestamp, this intersects the FINISHED set with the
  /// books actually read inside the period: fully derivable from stored data,
  /// and structurally unable to claim a book was finished in a month that has
  /// no supporting session.
  ///
  /// [AnalyticsPeriod.allTime] is the exception — over all history that
  /// intersection is simply the whole finished set, which is what a reader
  /// means by "books finished".
  static int _finishedInPeriod({
    required List<ShelfBook> library,
    required List<BookReadingStats> readInPeriod,
    required AnalyticsPeriod period,
  }) {
    final finishedIds = <String>{
      for (final entry in library)
        if (entry.isFinished) entry.id,
    };
    if (finishedIds.isEmpty) return 0;
    if (period == AnalyticsPeriod.allTime) return finishedIds.length;
    return readInPeriod
        .where((stats) => finishedIds.contains(stats.bookId))
        .length;
  }

  /// The pace series for the chart: one point per [bucket] across [from, to].
  ///
  /// Empty buckets are included with `pagesRead: 0`, so the chart shows the
  /// gaps rather than compressing them away and implying continuous reading.
  static List<PacePoint> paceSeries({
    required ReadingAnalytics analytics,
    required PaceBucket bucket,
  }) {
    final points = <PacePoint>[];
    final from = localDayFloor(analytics.from);
    final to = localDayFloor(analytics.to);

    switch (bucket) {
      case PaceBucket.hours:
        // One point per hour of today, from the reader's local midnight.
        for (var h = 0; h < 24; h++) {
          final start = from.add(Duration(hours: h));
          if (start.isAfter(to.add(const Duration(days: 1)))) break;
          final pages = analytics.sessions
              .where(
                (s) =>
                    s.startedAt.toLocal().year == start.year &&
                    s.startedAt.toLocal().month == start.month &&
                    s.startedAt.toLocal().day == start.day &&
                    s.startedAt.toLocal().hour == h,
              )
              .fold(0, (sum, s) => sum + s.pagesRead);
          points.add(
            PacePoint(
              bucketStart: start,
              pagesRead: pages,
              label: '${h.toString().padLeft(2, '0')}:00',
            ),
          );
        }
      case PaceBucket.days:
        var cursor = from;
        // A month is at most 31 points; a year would be 365, so the year uses
        // months instead.
        while (!cursor.isAfter(to)) {
          final next = cursor.add(const Duration(days: 1));
          final end = next.toUtc();
          final startUtc = cursor.toUtc();
          final pages = analytics.sessions
              .where(
                (s) =>
                    !s.startedAt.isBefore(startUtc) &&
                    s.startedAt.isBefore(end),
              )
              .fold(0, (sum, s) => sum + s.pagesRead);
          points.add(
            PacePoint(
              bucketStart: cursor,
              pagesRead: pages,
              label: '${cursor.day}',
            ),
          );
          cursor = next;
        }
      case PaceBucket.months:
        for (final month in analytics.monthly) {
          if (month.month.isBefore(from)) continue;
          if (month.month.isAfter(to)) break;
          points.add(
            PacePoint(
              bucketStart: month.month,
              pagesRead: month.pagesRead,
              label: _monthInitial(month.monthNumber),
            ),
          );
        }
    }
    return points;
  }

  /// The library keyed by book id, for the author/book insight lookups.
  static Map<String, Book> booksById(List<ShelfBook> library) => {
    for (final entry in library) entry.id: entry.book,
  };

  static String _monthInitial(int month) => const [
    'J',
    'F',
    'M',
    'A',
    'M',
    'J',
    'J',
    'A',
    'S',
    'O',
    'N',
    'D',
  ][month - 1];
}
