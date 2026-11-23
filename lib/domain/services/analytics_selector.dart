import '../models/reading_session.dart';
import '../models/reading_streak.dart';
import '../models/shelf_book.dart';

enum AnalyticsPeriodView { week, month, year, allTime }

class AnalyticsRange {
  const AnalyticsRange({required this.from, required this.to});
  final DateTime from;
  final DateTime to;
}

class AnalyticsSnapshot {
  const AnalyticsSnapshot({
    required this.period,
    required this.range,
    required this.sessions,
    required this.previousSessions,
    required this.streak,
  });

  final AnalyticsPeriodView period;
  final AnalyticsRange range;
  final List<ReadingSession> sessions;
  final List<ReadingSession> previousSessions;
  final ReadingStreak streak;

  int get pagesRead =>
      sessions.fold(0, (sum, session) => sum + session.pagesRead);
  int get previousPagesRead =>
      previousSessions.fold(0, (sum, session) => sum + session.pagesRead);
  Duration get readingTime =>
      sessions.fold(Duration.zero, (sum, session) => sum + session.duration);
  Duration get previousReadingTime => previousSessions.fold(
    Duration.zero,
    (sum, session) => sum + session.duration,
  );

  int get activeDays {
    final keys = <String>{};
    for (final session in sessions) {
      final local = session.startedAt.toLocal();
      keys.add('${local.year}-${local.month}-${local.day}');
    }
    return keys.length;
  }

  double get consistency {
    final days = _calendarDays(range);
    return days == 0 ? 0 : activeDays / days;
  }

  int get averageSessionMinutes => sessions.isEmpty
      ? 0
      : (readingTime.inSeconds / 60 / sessions.length).round();

  int get longestSessionMinutes => sessions.isEmpty
      ? 0
      : sessions
            .map((session) => session.duration.inMinutes)
            .reduce((a, b) => a > b ? a : b);

  int get pagesPerHour {
    final minutes = readingTime.inMinutes;
    return minutes == 0 ? 0 : (pagesRead * 60 / minutes).round();
  }

  int? get mostActiveHour {
    if (sessions.length < 3) return null;
    final buckets = List<int>.filled(24, 0);
    for (final session in sessions) {
      buckets[session.startedAt.toLocal().hour]++;
    }
    var peak = 0;
    for (var hour = 1; hour < 24; hour++) {
      if (buckets[hour] > buckets[peak]) peak = hour;
    }
    return buckets[peak] < 2 ? null : peak;
  }

  static int _calendarDays(AnalyticsRange range) {
    final from = DateTime(range.from.year, range.from.month, range.from.day);
    final to = DateTime(range.to.year, range.to.month, range.to.day);
    return to.difference(from).inDays + 1;
  }
}

/// One memoizable, pure analytics pass. UI state and repository I/O stay outside.
class AnalyticsSelector {
  const AnalyticsSelector._();

  static AnalyticsRange rangeFor({
    required AnalyticsPeriodView period,
    required DateTime now,
    required int offset,
    required List<ReadingSession> sessions,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (period) {
      AnalyticsPeriodView.week => () {
        final currentMonday = today.subtract(Duration(days: today.weekday - 1));
        final monday = currentMonday.add(Duration(days: 7 * offset));
        return AnalyticsRange(
          from: monday,
          to: monday.add(const Duration(days: 6)),
        );
      }(),
      AnalyticsPeriodView.month => () {
        final anchor = DateTime(now.year, now.month + offset);
        final last = DateTime(anchor.year, anchor.month + 1, 0);
        return AnalyticsRange(
          from: DateTime(anchor.year, anchor.month),
          to: last,
        );
      }(),
      AnalyticsPeriodView.year => () {
        final year = now.year + offset;
        return AnalyticsRange(from: DateTime(year), to: DateTime(year, 12, 31));
      }(),
      AnalyticsPeriodView.allTime => () {
        if (sessions.isEmpty) return AnalyticsRange(from: today, to: today);
        final first = sessions
            .map((session) => session.startedAt.toLocal())
            .reduce((a, b) => a.isBefore(b) ? a : b);
        return AnalyticsRange(
          from: DateTime(first.year, first.month, first.day),
          to: today,
        );
      }(),
    };
  }

  static AnalyticsRange previousRange(
    AnalyticsRange range,
    AnalyticsPeriodView period,
  ) {
    return switch (period) {
      AnalyticsPeriodView.week => AnalyticsRange(
        from: range.from.subtract(const Duration(days: 7)),
        to: range.to.subtract(const Duration(days: 7)),
      ),
      AnalyticsPeriodView.month => () {
        final from = DateTime(range.from.year, range.from.month - 1);
        final to = DateTime(from.year, from.month + 1, 0);
        return AnalyticsRange(from: from, to: to);
      }(),
      AnalyticsPeriodView.year => AnalyticsRange(
        from: DateTime(range.from.year - 1),
        to: DateTime(range.from.year - 1, 12, 31),
      ),
      AnalyticsPeriodView.allTime => AnalyticsRange(
        from: DateTime(1970),
        to: DateTime(1970),
      ),
    };
  }

  static AnalyticsSnapshot compute({
    required List<ReadingSession> sessions,
    required List<ShelfBook> library,
    required AnalyticsPeriodView period,
    required DateTime now,
    required int offset,
  }) {
    final range = rangeFor(
      period: period,
      now: now,
      offset: offset,
      sessions: sessions,
    );
    final inRange = sessions.where((session) {
      final local = session.startedAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      return !day.isBefore(range.from) && !day.isAfter(range.to);
    }).toList();
    final previousRangeValue = previousRange(range, period);
    final previous = period == AnalyticsPeriodView.allTime
        ? const <ReadingSession>[]
        : sessions.where((session) {
            final local = session.startedAt.toLocal();
            final day = DateTime(local.year, local.month, local.day);
            return !day.isBefore(previousRangeValue.from) &&
                !day.isAfter(previousRangeValue.to);
          }).toList();
    final streak = ReadingStreakCalculator.calculate(
      sessions.map((session) => session.startedAt.toLocal()),
      nowLocal: now,
    );
    return AnalyticsSnapshot(
      period: period,
      range: range,
      sessions: inRange,
      previousSessions: previous,
      streak: streak,
    );
  }
}
