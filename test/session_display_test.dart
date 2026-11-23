import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/features/session/presentation/session_display.dart';

void main() {
  group('formatSessionPages', () {
    test('uses the singular only for exactly one page', () {
      expect(formatSessionPages(0), '0 pages');
      expect(formatSessionPages(1), '1 page');
      expect(formatSessionPages(2), '2 pages');
      expect(formatSessionPages(125), '125 pages');
    });
  });

  group('formatSessionDuration', () {
    test('a sub-minute session still reports that it happened', () {
      expect(formatSessionDuration(Duration.zero), '<1 min');
      expect(formatSessionDuration(const Duration(seconds: 59)), '<1 min');
    });

    group('formatSessionStopwatch', () {
      test('shows minutes and seconds, then includes hours when needed', () {
        expect(formatSessionStopwatch(Duration.zero), '00:00');
        expect(
          formatSessionStopwatch(const Duration(minutes: 4, seconds: 32)),
          '04:32',
        );
        expect(
          formatSessionStopwatch(
            const Duration(hours: 1, minutes: 4, seconds: 2),
          ),
          '01:04:02',
        );
      });

      test('clamps a negative duration to zero', () {
        expect(formatSessionStopwatch(const Duration(seconds: -1)), '00:00');
      });
    });

    test('reports whole minutes', () {
      expect(formatSessionDuration(const Duration(minutes: 1)), '1 min');
      expect(formatSessionDuration(const Duration(minutes: 41)), '41 min');
      expect(formatSessionDuration(const Duration(minutes: 59)), '59 min');
    });

    test('switches to hours and keeps the minutes', () {
      expect(
        formatSessionDuration(const Duration(hours: 1, minutes: 12)),
        '1 hour 12 min',
      );
      expect(
        formatSessionDuration(const Duration(hours: 2, minutes: 5)),
        '2 hours 5 min',
      );
    });

    test('drops a zero minute component', () {
      expect(formatSessionDuration(const Duration(hours: 1)), '1 hour');
      expect(formatSessionDuration(const Duration(hours: 3)), '3 hours');
    });

    test('a very long session is not truncated to days', () {
      expect(
        formatSessionDuration(const Duration(days: 2, hours: 4)),
        '52 hours',
      );
      expect(
        formatSessionDuration(const Duration(days: 1, hours: 3, minutes: 15)),
        '27 hours 15 min',
      );
    });
  });

  // These formatters take a timestamp the caller has already converted to
  // local time, so these tests use local DateTimes and are independent of the
  // host timezone.
  group('formatSessionClockTime', () {
    test('renders a 12-hour clock with a meridiem', () {
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 22, 32)), '10:32 PM');
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 9, 5)), '9:05 AM');
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 15, 0)), '3:00 PM');
    });

    test('renders midnight and noon as 12', () {
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 0, 0)), '12:00 AM');
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 12, 0)), '12:00 PM');
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 12, 30)), '12:30 PM');
    });

    test('always pads minutes to two digits', () {
      expect(formatSessionClockTime(DateTime(2026, 10, 7, 13, 7)), '1:07 PM');
    });
  });

  group('formatSessionDay', () {
    final now = DateTime(2026, 10, 7);

    test('omits the year for the current year', () {
      expect(
        formatSessionDay(DateTime(2026, 10, 7, 21, 32), localNow: now),
        'Oct 7',
      );
    });

    test('includes the year for anything older', () {
      expect(
        formatSessionDay(DateTime(2025, 3, 2), localNow: now),
        'Mar 2, 2025',
      );
    });

    test('covers every month name', () {
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      for (var i = 0; i < months.length; i++) {
        expect(
          formatSessionDay(DateTime(2026, i + 1, 15), localNow: now),
          '${months[i]} 15',
        );
      }
    });
  });

  group('formatSessionPageRange', () {
    test('renders the covered range with an arrow', () {
      expect(formatSessionPageRange(182, 207), '182 → 207');
      expect(formatSessionPageRange(0, 0), '0 → 0');
    });
  });
}
