import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/services/reading_heatmap.dart';

void main() {
  group('bucketMinutesByDay', () {
    test('splits a session across local midnight', () {
      final minutes = bucketMinutesByDay([
        ReadingSession(
          id: 'overnight',
          bookId: 'book',
          startedAt: DateTime(2026, 11, 21, 23, 30),
          endedAt: DateTime(2026, 11, 22, 0, 30),
          startPage: 10,
          endPage: 18,
        ),
      ]);

      expect(minutes, {'2026-11-21': 30, '2026-11-22': 30});
    });

    test('combines partial-minute sessions before rounding down', () {
      final minutes = bucketMinutesByDay([
        ReadingSession(
          id: 'first',
          bookId: 'book',
          startedAt: DateTime(2026, 3, 10, 9),
          endedAt: DateTime(2026, 3, 10, 9, 0, 45),
          startPage: 0,
          endPage: 1,
        ),
        ReadingSession(
          id: 'second',
          bookId: 'book',
          startedAt: DateTime(2026, 3, 10, 10),
          endedAt: DateTime(2026, 3, 10, 10, 0, 45),
          startPage: 1,
          endPage: 2,
        ),
      ]);

      expect(minutes, {'2026-03-10': 1});
    });
  });

  group('getIntensityLevel', () {
    test('uses the 60-minute baseline thresholds', () {
      expect(getIntensityLevel(0, goalMinutes: 60), 0);
      expect(getIntensityLevel(1, goalMinutes: 60), 1);
      expect(getIntensityLevel(15, goalMinutes: 60), 2);
      expect(getIntensityLevel(30, goalMinutes: 60), 3);
      expect(getIntensityLevel(60, goalMinutes: 60), 4);
    });

    test('scales thresholds with the daily goal', () {
      expect(getIntensityLevel(4, goalMinutes: 20), 1);
      expect(getIntensityLevel(5, goalMinutes: 20), 2);
      expect(getIntensityLevel(10, goalMinutes: 20), 3);
      expect(getIntensityLevel(20, goalMinutes: 20), 4);
    });
  });

  group('week matrices', () {
    test('contains each day of a leap year in its calendar week', () {
      final weeks = buildWeekMatrix(year: 2024);
      final days = weeks.expand((week) => week).whereType<DateTime>().toList();

      expect(weeks.every((week) => week.length == 7), isTrue);
      expect(days, hasLength(366));
      expect(days.first, DateTime(2024, 1, 1));
      expect(days.last, DateTime(2024, 12, 31));
    });

    test('the recent matrix has 52 columns and ends on the selected day', () {
      final today = DateTime(2026, 11, 21);
      final weeks = buildRecentWeekMatrix(endDate: today);
      final days = weeks.expand((week) => week).whereType<DateTime>().toList();

      expect(weeks, hasLength(52));
      expect(weeks.every((week) => week.length == 7), isTrue);
      expect(days.last, today);
      expect(days.every((day) => !day.isAfter(today)), isTrue);
      expect(days.first, DateTime(2025, 11, 24));
    });
  });

  test('streak calculation crosses leap day using calendar dates', () {
    final streaks = computeStreaks({
      '2024-02-28': 15,
      '2024-02-29': 20,
      '2024-03-01': 30,
    }, DateTime(2024, 3, 1));

    expect(streaks.current, 3);
    expect(streaks.longest, 3);
    expect(streaks.bestDay, DateTime(2024, 3, 1));
    expect(streaks.bestMinutes, 30);
  });
}
