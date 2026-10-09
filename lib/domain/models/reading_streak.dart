/// Reading streaks, derived from reading days.
///
/// A **reading day** is a local calendar day containing at least one completed
/// session with a positive duration.
///
/// What deliberately does *not* count as reading, per the product definition:
/// adding a book, opening a book, changing progress, editing metadata, or
/// starting a session that was never ended. Only persisted, completed sessions
/// can produce a reading day, so an abandoned session can never extend a
/// streak.
///
/// This is a pure function of a set of local day keys: no storage, no clock
/// read inside the calculation. [nowLocal] is passed in so the answer is
/// deterministic under test.
library;

import 'reading_activity.dart';

/// Current and longest consecutive-day streaks.
class ReadingStreak {
  /// Consecutive reading days ending at today (or yesterday — see
  /// [ReadingStreakCalculator.calculate]).
  final int current;

  /// The longest run of consecutive reading days ever recorded.
  final int longest;

  /// Total distinct days with reading, across all history.
  final int totalReadingDays;

  /// Whether [current] ends today rather than yesterday.
  final bool currentIncludesToday;

  /// The first day of the current run, local midnight. `null` when
  /// [current] is zero.
  final DateTime? currentStartedOn;

  const ReadingStreak({
    this.current = 0,
    this.longest = 0,
    this.totalReadingDays = 0,
    this.currentIncludesToday = false,
    this.currentStartedOn,
  });

  static const ReadingStreak empty = ReadingStreak();

  bool get hasStreak => current > 0;

  /// True when the current run stops at yesterday, meaning it is still alive
  /// but today's reading has not been logged yet.
  ///
  /// This is the deliberate semantic for "today has no session": a streak is
  /// only *broken* by a whole day with no reading. Reporting 0 at 9am simply
  /// because nothing has been read yet today would make every morning look
  /// like a reset, so the run is measured from the most recent reading day and
  /// flagged with this.
  bool get isAtRisk => current > 0 && !currentIncludesToday;
}

/// Computes streaks from reading days. Stateless and side-effect free.
class ReadingStreakCalculator {
  const ReadingStreakCalculator._();

  /// Streaks over [readingDays] (local midnights, any order, duplicates ok).
  ///
  /// [nowLocal] anchors "today". Days in the future are ignored: a clock skew
  /// or a hand-entered session dated ahead must not fabricate a streak.
  static ReadingStreak calculate(
    Iterable<DateTime> readingDays, {
    required DateTime nowLocal,
  }) {
    final today = localDayFloor(nowLocal);

    final days = <DateTime>{
      for (final day in readingDays)
        // Floor first so a caller can pass any instant on the day.
        if (!localDayFloor(day).isAfter(today)) localDayFloor(day),
    };
    if (days.isEmpty) return ReadingStreak.empty;

    final sorted = days.toList()..sort();

    var longest = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      if (_isNextDay(sorted[i - 1], sorted[i])) {
        run++;
        if (run > longest) longest = run;
      } else {
        run = 1;
      }
    }

    // Current streak: walk back from today. If today itself has no reading but
    // yesterday does, the run counts from yesterday (see [ReadingStreak.isAtRisk]).
    final mostRecent = sorted.last;
    final gapFromToday = today.difference(mostRecent).inDays;
    int current = 0;
    bool includesToday = false;
    DateTime? startedOn;

    if (gapFromToday == 0 || gapFromToday == 1) {
      includesToday = gapFromToday == 0;
      var cursor = mostRecent;
      var count = 1;
      for (var i = sorted.length - 2; i >= 0; i--) {
        if (_isNextDay(sorted[i], cursor)) {
          count++;
          cursor = sorted[i];
        } else {
          break;
        }
      }
      current = count;
      startedOn = cursor;
    }

    return ReadingStreak(
      current: current,
      longest: longest,
      totalReadingDays: days.length,
      currentIncludesToday: includesToday,
      currentStartedOn: startedOn,
    );
  }

  /// True when [later] is exactly one calendar day after [earlier].
  ///
  /// Compares calendar fields rather than adding 24h, so a DST transition
  /// (a 23- or 25-hour local day) does not split a genuine streak.
  static bool _isNextDay(DateTime earlier, DateTime later) {
    if (later.year != earlier.year ||
        later.month != earlier.month ||
        later.day != earlier.day) {
      return false;
    }
    final next = DateTime(earlier.year, earlier.month, earlier.day + 1);
    return later.year == next.year &&
        later.month == next.month &&
        later.day == next.day;
  }
}