import 'dart:math' as math;

import '../models/reading_session.dart';

Map<String, int> bucketMinutesByDay(Iterable<ReadingSession> sessions) {
  final millisecondsByDay = <String, int>{};
  for (final session in sessions) {
    var cursor = session.startedAt.toLocal();
    final end = session.endedAt.toLocal();
    while (cursor.isBefore(end)) {
      final segmentEnd = DateTime(cursor.year, cursor.month, cursor.day + 1);
      final next = end.isBefore(segmentEnd) ? end : segmentEnd;
      final segmentMilliseconds =
          next.millisecondsSinceEpoch - cursor.millisecondsSinceEpoch;
      if (segmentMilliseconds > 0) {
        final key = heatmapDayKey(cursor);
        millisecondsByDay[key] =
            (millisecondsByDay[key] ?? 0) + segmentMilliseconds;
      }
      cursor = next;
    }
  }
  return {
    for (final entry in millisecondsByDay.entries)
      entry.key: entry.value ~/ Duration.millisecondsPerMinute,
  };
}

int getIntensityLevel(int minutes, {int goalMinutes = 20}) {
  if (minutes <= 0) return 0;
  final goal = goalMinutes > 0 ? goalMinutes : 60;
  final first = (goal / 4).ceil();
  final second = math.max(first + 1, (goal / 2).ceil());
  final third = math.max(second + 1, goal);
  if (minutes < first) return 1;
  if (minutes < second) return 2;
  if (minutes < third) return 3;
  return 4;
}

/// The minutes that count as a "full" day on a reader's own heatmap: the
/// 95th percentile of their non-zero days, so one marathon day does not wash
/// every other day out to the palest shade. Zero when there is no reading.
int heatScaleMax(Iterable<int> minutesPerDay) {
  final active = minutesPerDay.where((m) => m > 0).toList()..sort();
  if (active.isEmpty) return 0;
  final index = ((active.length - 1) * 0.95).round();
  return active[index];
}

/// GitHub-style intensity, 0–4, relative to the reader's own [scaleMax]
/// (see [heatScaleMax]): their fullest days are the darkest square and the
/// rest spread across the ramp in proportion. Any reading is at least 1.
int relativeHeatLevel(int minutes, int scaleMax) {
  if (minutes <= 0) return 0;
  if (scaleMax <= 0) return 4;
  return (minutes * 4 / scaleMax).ceil().clamp(1, 4);
}

/// The years a heatmap offers: from the first year with any reading up to
/// [currentYear], newest first. Only the current year when there is none.
List<int> heatmapYears(Iterable<String> dayKeys, int currentYear) {
  var first = currentYear;
  for (final key in dayKeys) {
    final year = int.tryParse(key.split('-').first);
    if (year != null && year < first) first = year;
  }
  return [for (var year = currentYear; year >= first; year--) year];
}

String heatmapDayKey(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

List<List<DateTime?>> buildWeekMatrix({
  required int year,
  int weekStart = DateTime.monday,
}) {
  final first = DateTime(year, 1, 1);
  final last = DateTime(year, 12, 31);
  final start = _weekStartFor(first, weekStart);
  final end = _weekStartFor(last, weekStart);
  final weeks = <List<DateTime?>>[];
  for (
    var weekIndex = 0;
    weekIndex <= _calendarDayDistance(start, end) ~/ 7;
    weekIndex++
  ) {
    final week = <DateTime?>[];
    for (var row = 0; row < 7; row++) {
      final day = _calendarDate(start, weekIndex * 7 + row);
      week.add(day.year == year ? day : null);
    }
    weeks.add(week);
  }
  return weeks;
}

List<List<DateTime?>> buildRecentWeekMatrix({
  required DateTime endDate,
  int weekStart = DateTime.monday,
}) {
  final last = DateTime(endDate.year, endDate.month, endDate.day);
  final end = _weekStartFor(last, weekStart);
  final start = _calendarDate(end, -7 * 51);
  return [
    for (var week = 0; week < 52; week++)
      [
        for (var row = 0; row < 7; row++)
          if (_calendarDate(start, week * 7 + row).isAfter(last))
            null
          else
            _calendarDate(start, week * 7 + row),
      ],
  ];
}

({int current, int longest, DateTime? bestDay, int bestMinutes}) computeStreaks(
  Map<String, int> minutesByDay,
  DateTime now,
) {
  final active = minutesByDay.entries
      .where((entry) => entry.value > 0)
      .map((entry) => _dayOrdinal(DateTime.parse(entry.key)))
      .toSet();
  if (active.isEmpty) {
    return (current: 0, longest: 0, bestDay: null, bestMinutes: 0);
  }
  final sorted = active.toList()..sort();
  var longest = 1;
  var run = 1;
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i] - sorted[i - 1] == 1) {
      run++;
      longest = longest > run ? longest : run;
    } else {
      run = 1;
    }
  }
  final today = _dayOrdinal(now);
  var cursor = active.contains(today)
      ? today
      : active.contains(today - 1)
      ? today - 1
      : null;
  var current = 0;
  while (cursor != null && active.contains(cursor)) {
    current++;
    cursor--;
  }
  DateTime? bestDay;
  var bestMinutes = 0;
  for (final entry in minutesByDay.entries) {
    if (entry.value > bestMinutes) {
      bestMinutes = entry.value;
      final day = DateTime.parse(entry.key);
      bestDay = DateTime(day.year, day.month, day.day);
    }
  }
  return (
    current: current,
    longest: longest,
    bestDay: bestDay,
    bestMinutes: bestMinutes,
  );
}

DateTime _weekStartFor(DateTime date, int weekStart) {
  final offset = (date.weekday - weekStart + 7) % 7;
  return _calendarDate(date, -offset);
}

DateTime _calendarDate(DateTime date, int offset) =>
    DateTime(date.year, date.month, date.day + offset);

int _calendarDayDistance(DateTime start, DateTime end) =>
    _dayOrdinal(end) - _dayOrdinal(start);

int _dayOrdinal(DateTime date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).difference(DateTime.utc(1970)).inDays;
