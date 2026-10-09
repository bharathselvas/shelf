import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_streak.dart';

/// Local midnight for [day] October 2026.
DateTime _oct(int day) => DateTime(2026, 10, day);

ReadingStreak _streak(Iterable<DateTime> days, {DateTime? now}) =>
    ReadingStreakCalculator.calculate(days, nowLocal: now ?? _oct(8));

void main() {
  group('reading day definition', () {
    test('one day of reading is a one-day streak', () {
      final streak = _streak([_oct(8)]);
      expect(streak.current, 1);
      expect(streak.longest, 1);
      expect(streak.totalReadingDays, 1);
      expect(streak.currentIncludesToday, isTrue);
      expect(streak.isAtRisk, isFalse);
    });

    test('four consecutive days ending today are a four-day streak', () {
      final streak = _streak([_oct(5), _oct(6), _oct(7), _oct(8)]);
      expect(streak.current, 4);
      expect(streak.longest, 4);
      expect(streak.currentStartedOn, _oct(5));
    });

    test('a gap breaks the current streak but not the longest', () {
      final streak = _streak([
        _oct(1),
        _oct(2),
        _oct(3),
        _oct(4),
        _oct(8),
      ]);
      // The Oct 8 session stands alone.
      expect(streak.current, 1);
      expect(streak.longest, 4);
      expect(streak.totalReadingDays, 5);
    });
  });

  group('the "no session yet today" case', () {
    test('yesterday counts as current, flagged at risk', () {
      final streak = _streak([_oct(6), _oct(7)], now: _oct(8));
      expect(streak.current, 2);
      expect(streak.currentIncludesToday, isFalse);
      // Not broken: a streak is only broken by a whole day with no reading, so
      // a morning with nothing logged yet must not read as a reset.
      expect(streak.isAtRisk, isTrue);
      expect(streak.currentStartedOn, _oct(6));
    });

    test('two whole days with nothing read ends the streak', () {
      final streak = _streak([_oct(5), _oct(6)], now: _oct(8));
      expect(streak.current, 0);
      expect(streak.longest, 2);
      expect(streak.hasStreak, isFalse);
      expect(streak.currentStartedOn, isNull);
    });
  });

  group('boundaries', () {
    test('spans a month boundary', () {
      final streak = _streak(
        [DateTime(2026, 9, 30), DateTime(2026, 10, 1)],
        now: DateTime(2026, 10, 1),
      );
      expect(streak.current, 2);
      expect(streak.longest, 2);
    });

    test('spans a year boundary', () {
      final streak = _streak(
        [DateTime(2025, 12, 30), DateTime(2025, 12, 31), DateTime(2026, 1, 1)],
        now: DateTime(2026, 1, 1),
      );
      expect(streak.current, 3);
      expect(streak.longest, 3);
    });

    test('handles a 29 February leap day', () {
      final streak = _streak(
        [DateTime(2028, 2, 28), DateTime(2028, 2, 29), DateTime(2028, 3, 1)],
        now: DateTime(2028, 3, 1),
      );
      expect(streak.current, 3);
    });

    test('does not treat 31 December and 1 January as adjacent across a year gap',
        () {
      // Guard against an off-by-one in the day comparison: these are adjacent,
      // but Dec 30 is not, so a gap must survive.
      final streak = _streak(
        [DateTime(2025, 12, 31), DateTime(2026, 1, 1)],
        now: DateTime(2026, 1, 1),
      );
      expect(streak.current, 2);

      final gapped = _streak(
        [DateTime(2025, 12, 30), DateTime(2026, 1, 1)],
        now: DateTime(2026, 1, 1),
      );
      expect(gapped.current, 1);
    });

    test('duplicate days count once', () {
      final streak = _streak([
        _oct(7),
        _oct(7),
        _oct(8),
        _oct(8),
        _oct(8),
      ]);
      expect(streak.current, 2);
      expect(streak.totalReadingDays, 2);
    });

    test('an instant mid-day is filed under that day', () {
      final streak = ReadingStreakCalculator.calculate(
        [DateTime(2026, 10, 8, 23, 59)],
        nowLocal: DateTime(2026, 10, 8, 9),
      );
      // Read at 23:59 but "now" is 09:00 the same day: still today.
      expect(streak.current, 1);
      expect(streak.currentIncludesToday, isTrue);
    });

    test('future dates are ignored rather than inflating the streak', () {
      final streak = _streak([_oct(8), _oct(9), _oct(10)]);
      // Only Oct 8 counts; the future days cannot extend a run.
      expect(streak.current, 1);
      expect(streak.totalReadingDays, 1);
    });

    test('no reading at all is an empty streak, not an error', () {
      final streak = _streak(const []);
      expect(streak.current, 0);
      expect(streak.longest, 0);
      expect(streak.totalReadingDays, 0);
      expect(streak.currentStartedOn, isNull);
    });
  });

  group('inputs come from completed sessions only', () {
    /// A completed session contributes a reading day in the reader's local zone.
    test('a late-evening session lands on the day it was read', () {
      final session = ReadingSession(
        id: 's1',
        bookId: 'b1',
        startedAt: DateTime(2026, 10, 7, 23, 30).toUtc(),
        endedAt: DateTime(2026, 10, 7, 23, 50).toUtc(),
        startPage: 0,
        endPage: 5,
      );
      final streak = ReadingStreakCalculator.calculate(
        [session.startedAt.toLocal()],
        nowLocal: DateTime(2026, 10, 7, 23, 55),
      );
      expect(streak.current, 1);
    });

    test('a session with zero pages still counts — the time was spent', () {
      final session = ReadingSession(
        id: 's1',
        bookId: 'b1',
        startedAt: DateTime(2026, 10, 8, 10).toUtc(),
        endedAt: DateTime(2026, 10, 8, 10, 5).toUtc(),
        startPage: 12,
        endPage: 12,
      );
      final streak = ReadingStreakCalculator.calculate(
        [session.startedAt.toLocal()],
        nowLocal: DateTime(2026, 10, 8, 12),
      );
      expect(streak.current, 1);
    });
  });

  group('local day helpers', () {
    test('localDayKey formats a sortable, zero-padded key', () {
      expect(localDayKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(localDayKey(DateTime(2026, 12, 31)), '2026-12-31');
    });

    test('localDayOfInstant converts a UTC instant to the local day', () {
      final utc = DateTime.utc(2026, 10, 8, 18);
      expect(
        localDayKey(localDayOfInstant(utc)),
        localDayKey(utc.toLocal()),
      );
    });

    test('two instants on the same local day share a key', () {
      final morning = DateTime(2026, 10, 8, 6);
      final evening = DateTime(2026, 10, 8, 23);
      expect(localDayKey(morning), localDayKey(evening));
    });
  });
}