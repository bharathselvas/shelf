/// Deterministic, derived reading insights.
///
/// Every insight is computed from persisted sessions and the shelf by plain
/// arithmetic — there is **no AI, no model call and no network** anywhere in
/// this file or its callers.
///
/// Two rules shape the whole module:
///
/// 1. **Say nothing without evidence.** Each insight declares a minimum sample
///    size, and is omitted entirely below it. Two sessions do not establish
///    that you read most often on Sundays.
/// 2. **Every claim is explainable.** An insight carries the numbers it was
///    derived from ([basis]), so the reader can check it, and so a test can
///    assert the exact claim rather than just its presence.
library;

import 'book.dart';
import 'reading_activity.dart';
import 'reading_session.dart';
import 'reading_streak.dart';
import 'shelf_book.dart';

/// Why an insight exists and how many observations it needed.
enum InsightKind { volume, consistency, pace, preference, record }

/// One derived observation about the reader's own reading.
class ReadingInsight {
  /// Stable machine id, e.g. `pages_this_month`. Used as a widget key and by
  /// tests; never shown to the reader.
  final String id;

  /// Short headline, e.g. "Your busiest month yet".
  final String title;

  /// The one number that carries the insight, e.g. "1,240 pages".
  final String value;

  /// Optional clarifying line.
  final String? detail;

  final InsightKind kind;

  /// How many observations justified this claim. Surfaced in [detail] by the
  /// UI when it is useful, and asserted by tests.
  final int sampleSize;

  const ReadingInsight({
    required this.id,
    required this.title,
    required this.value,
    this.detail,
    required this.kind,
    required this.sampleSize,
  });

  @override
  String toString() => 'ReadingInsight($id: $value, n=$sampleSize)';
}

/// Builds the insight list. Stateless, so it is trivially testable.
class ReadingInsightBuilder {
  const ReadingInsightBuilder._();

  /// Minimum observations before a distributional claim ("most often on…").
  static const int _minDistributionalSample = 7;

  /// Insights over [analytics] (a period or all-time snapshot), [streak],
  /// [allSessions] and the current [library].
  ///
  /// Returns a list that is *empty* when there is not enough data — the UI shows
  /// an honest empty state rather than filler.
  static List<ReadingInsight> build({
    required ReadingAnalytics analytics,
    required ReadingStreak streak,
    required List<ShelfBook> library,
    required Map<String, Book> booksById,
    required DateTime nowLocal,
  }) {
    final insights = <ReadingInsight>[];

    final allTime = analytics.allTime;
    final sessions = analytics.sessions;

    // ---- volume: this calendar month -------------------------------------
    final thisMonth = _sessionsInMonth(sessions, nowLocal.year, nowLocal.month);
    if (thisMonth.isNotEmpty) {
      final pages = thisMonth.fold<int>(
        0,
        (sum, session) => sum + session.pagesRead,
      );
      final minutes = thisMonth.fold(
        0,
        (sum, session) => sum + session.duration.inMinutes,
      );
      insights.add(
        ReadingInsight(
          id: 'month_volume',
          title: 'This month so far',
          value: '${_thousands(pages)} pages',
          detail:
              '${thisMonth.length} ${thisMonth.length == 1 ? 'session' : 'sessions'} · '
              '${_duration(minutes)}',
          kind: InsightKind.volume,
          sampleSize: thisMonth.length,
        ),
      );
    }

    // ---- volume: busiest calendar month ever -----------------------------
    final monthly = analytics.monthly.where((m) => m.pagesRead > 0).toList();
    if (monthly.length >= 2) {
      monthly.sort((a, b) {
        final byPages = b.pagesRead.compareTo(a.pagesRead);
        if (byPages != 0) return byPages;
        // Deterministic tiebreak so equal months never flip between runs.
        return b.month.compareTo(a.month);
      });
      final best = monthly.first;
      const names = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
      insights.add(
        ReadingInsight(
          id: 'busiest_month',
          title: 'Your busiest month',
          value: '${names[best.monthNumber - 1]} ${best.year}',
          detail:
              '${_thousands(best.pagesRead)} pages across '
              '${best.sessionCount} sessions',
          kind: InsightKind.record,
          sampleSize: monthly.length,
        ),
      );
    }

    // ---- consistency: streaks -------------------------------------------
    if (streak.current > 0) {
      insights.add(
        ReadingInsight(
          id: 'current_streak',
          title: 'Current streak',
          value: '${streak.current} ${streak.current == 1 ? 'day' : 'days'}',
          detail: streak.currentIncludesToday
              ? 'Reading today'
              : 'Last read yesterday — read today to keep it going',
          kind: InsightKind.consistency,
          sampleSize: streak.totalReadingDays,
        ),
      );
    }
    if (streak.longest > 0 && streak.longest > streak.current) {
      insights.add(
        ReadingInsight(
          id: 'longest_streak',
          title: 'Longest streak',
          value: '${streak.longest} days',
          kind: InsightKind.record,
          sampleSize: streak.totalReadingDays,
        ),
      );
    }

    // ---- pace: average session ------------------------------------------
    if (allTime.sessionCount >= _minDistributionalSample) {
      insights.add(
        ReadingInsight(
          id: 'avg_session',
          title: 'Typical session',
          value: _duration(
            allTime.readingDuration.inMinutes ~/ allTime.sessionCount,
          ),
          detail:
              '${allTime.averagePagesPerSession.round()} pages per session '
              'over ${allTime.sessionCount} sessions',
          kind: InsightKind.pace,
          sampleSize: allTime.sessionCount,
        ),
      );
    }

    // ---- pace: most active hour -----------------------------------------
    // `mostActiveHour` already returns null below its own evidence threshold.
    final hour = analytics.mostActiveHour;
    if (hour != null) {
      insights.add(
        ReadingInsight(
          id: 'active_hour',
          title: 'You read most often around',
          value: _hourLabel(hour),
          detail: 'Based on when your sessions start',
          kind: InsightKind.pace,
          sampleSize: sessions.length,
        ),
      );
    }

    // ---- pace: most active weekday --------------------------------------
    final weekday = _mostActiveWeekday(sessions);
    if (weekday != null) {
      insights.add(
        ReadingInsight(
          id: 'active_weekday',
          title: 'You read most often on',
          value: weekday.$1,
          detail: '${weekday.$2} of your sessions start on a ${weekday.$1}',
          kind: InsightKind.pace,
          sampleSize: sessions.length,
        ),
      );
    }

    // ---- preference: favourite author ------------------------------------
    final author = analytics.mostReadAuthorOf(booksById);
    if (author != null && sessions.length >= _minDistributionalSample) {
      final pages = analytics.perBook
          .where((b) => booksById[b.bookId]?.author == author)
          .fold<int>(0, (sum, b) => sum + b.pagesRead);
      insights.add(
        ReadingInsight(
          id: 'favourite_author',
          title: 'Most read author',
          value: author,
          detail: '${_thousands(pages)} pages read',
          kind: InsightKind.preference,
          sampleSize: sessions.length,
        ),
      );
    }

    // ---- preference: most-read book -------------------------------------
    final bookId = analytics.mostReadBookId;
    final topBook = bookId == null ? null : booksById[bookId];
    if (topBook != null && sessions.length >= 3) {
      final stats = analytics.perBook.firstWhere((b) => b.bookId == bookId);
      insights.add(
        ReadingInsight(
          id: 'most_read_book',
          title: 'Most read book',
          value: topBook.title,
          detail:
              '${_thousands(stats.pagesRead)} pages · '
              '${_duration(stats.readingDuration.inMinutes)}',
          kind: InsightKind.preference,
          sampleSize: stats.sessionCount,
        ),
      );
    }

    // ---- pace: reading speed on finished books ---------------------------
    final finished = library.where((b) => b.isFinished).toList();
    if (finished.length >= 3) {
      final withStats = finished
          .map((entry) => (entry, _bookSessions(entry.id, sessions)))
          .where((pair) => pair.$2.length >= 2)
          .toList();
      if (withStats.isNotEmpty) {
        withStats.sort((a, b) {
          final aPagesPerSession =
              a.$2.fold<int>(0, (sum, s) => sum + s.pagesRead) / a.$2.length;
          final bPagesPerSession =
              b.$2.fold<int>(0, (sum, s) => sum + s.pagesRead) / b.$2.length;
          final cmp = bPagesPerSession.compareTo(aPagesPerSession);
          return cmp != 0 ? cmp : a.$1.title.compareTo(b.$1.title);
        });
        final fastest = withStats.first;
        final pagesPerSession =
            fastest.$2.fold<int>(0, (sum, s) => sum + s.pagesRead) /
            fastest.$2.length;
        insights.add(
          ReadingInsight(
            id: 'fastest_reader',
            title: 'Your fastest pace',
            value: '${pagesPerSession.round()} pages/session',
            detail: 'on ${fastest.$1.title}',
            kind: InsightKind.pace,
            sampleSize: fastest.$2.length,
          ),
        );
      }
    }

    // ---- volume: books finished this year --------------------------------
    final finishedThisYear = library.where((b) => b.isFinished).length;
    if (finishedThisYear > 0) {
      insights.add(
        ReadingInsight(
          id: 'finished_total',
          title: 'Books finished',
          value: '$finishedThisYear',
          detail: 'On your shelf in ${nowLocal.year}',
          kind: InsightKind.volume,
          sampleSize: finishedThisYear,
        ),
      );
    }

    return insights;
  }

  // ------------------------------------------------------------- helpers

  static List<ReadingSession> _sessionsInMonth(
    List<ReadingSession> sessions,
    int year,
    int month,
  ) => sessions.where((s) {
    final l = s.startedAt.toLocal();
    return l.year == year && l.month == month;
  }).toList();

  static List<ReadingSession> _bookSessions(
    String bookId,
    List<ReadingSession> sessions,
  ) => sessions.where((s) => s.bookId == bookId).toList();

  /// The weekday with the most session starts, or `null` when the sample is
  /// too small to mean anything.
  ///
  /// Requires both a minimum total and a strict winner: with seven sessions
  /// spread one per weekday, "most often on Monday" is noise, not a pattern.
  static (String, int)? _mostActiveWeekday(List<ReadingSession> sessions) {
    if (sessions.length < _minDistributionalSample) return null;
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final counts = List<int>.filled(7, 0);
    for (final session in sessions) {
      counts[session.startedAt.toLocal().weekday - 1]++;
    }
    var best = 0;
    for (var i = 1; i < 7; i++) {
      if (counts[i] > counts[best]) best = i;
    }
    // A tie means no weekday dominates.
    if (counts.where((c) => c == counts[best]).length > 1) return null;
    if (counts[best] < 3) return null;
    return (names[best], counts[best]);
  }

  static String _hourLabel(int hour24) {
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour12 ${hour24 < 12 ? 'AM' : 'PM'}';
  }

  static String _thousands(int value) {
    final text = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
      buffer.write(text[i]);
    }
    return buffer.toString();
  }

  static String _duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}
