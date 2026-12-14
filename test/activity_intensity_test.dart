import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/domain/services/activity_intensity.dart';

/// The intensity scale, and the activity definition behind it.
///
/// The bands are absolute so that a colour means the same amount of reading on
/// every month. That is the property a reader relies on when they page back
/// through their history and compare two months.
void main() {
  group('the intensity bands', () {
    test('a day with no reading is band 0', () {
      expect(ActivityIntensity.level(Duration.zero), 0);
    });

    test('the band boundaries are exactly where they are documented', () {
      expect(ActivityIntensity.level(const Duration(minutes: 1)), 1);
      expect(ActivityIntensity.level(const Duration(minutes: 15)), 1);
      expect(ActivityIntensity.level(const Duration(minutes: 16)), 2);
      expect(ActivityIntensity.level(const Duration(minutes: 30)), 2);
      expect(ActivityIntensity.level(const Duration(minutes: 31)), 3);
      expect(ActivityIntensity.level(const Duration(minutes: 60)), 3);
      expect(ActivityIntensity.level(const Duration(minutes: 61)), 4);
      expect(ActivityIntensity.level(const Duration(hours: 5)), 4);
    });

    test('a negative duration is treated as no reading', () {
      // Defensive: the model forbids it, but the scale must not produce a
      // negative band if one ever arrives.
      expect(ActivityIntensity.level(const Duration(minutes: -5)), 0);
    });

    test('a sub-minute session is still band 1, not 0', () {
      // Twenty seconds of reading is reading. Rounding it away to "no
      // reading" would hide a real session.
      expect(ActivityIntensity.level(const Duration(seconds: 20)), 1);
    });

    test('every band has a label and a short label', () {
      for (var level = 0; level < ActivityIntensity.bandCount; level++) {
        expect(ActivityIntensity.labelForLevel(level), isNotEmpty);
        expect(ActivityIntensity.shortLabelForLevel(level), isNotEmpty);
      }
    });

    test('the scale description names every band', () {
      final description = ActivityIntensity.scaleDescription;
      for (var level = 0; level < ActivityIntensity.bandCount; level++) {
        expect(description, contains(ActivityIntensity.labelForLevel(level)));
      }
    });
  });

  group('the scale is the same for every month', () {
    test(
      'the same duration is the same band regardless of when it was read',
      () {
        // The whole point of absolute bands: paging back to another month must
        // not re-scale the ramp, or two months could not be compared.
        const duration = Duration(minutes: 25);
        expect(ActivityIntensity.level(duration), 2);
        expect(
          ActivityIntensity.level(duration),
          ActivityIntensity.level(duration),
        );
      },
    );

    test('a busier month does not push a quiet day up a band', () {
      // A reader's best month must not recolour their ordinary days.
      final ordinaryDay = const Duration(minutes: 20);
      final before = ActivityIntensity.level(ordinaryDay);
      // A 6-hour session elsewhere in the month changes nothing about this.
      ActivityIntensity.level(const Duration(hours: 6));
      expect(ActivityIntensity.level(ordinaryDay), before);
    });
  });

  group('looking up a day', () {
    test('finds the activity for a day', () {
      final activity = [
        DailyReadingActivity(
          date: DateTime(2026, 10, 8),
          sessionCount: 1,
          pagesRead: 20,
          readingDuration: const Duration(minutes: 40),
        ),
      ];

      final found = ActivityIntensity.activityFor(
        activity,
        DateTime(2026, 10, 8, 23),
      );
      expect(found.sessionCount, 1);
      expect(found.pagesRead, 20);
    });

    test('returns an empty day for one with no activity', () {
      final found = ActivityIntensity.activityFor(
        const [],
        DateTime(2026, 10, 8),
      );
      expect(found.isEmpty, isTrue);
      expect(found.date, DateTime(2026, 10, 8));
    });

    test('matches on the local day, not the instant', () {
      // A day that has activity is found from any instant on it.
      final activity = [
        DailyReadingActivity(date: DateTime(2026, 10, 8), sessionCount: 1),
      ];
      expect(
        ActivityIntensity.activityFor(
          activity,
          DateTime(2026, 10, 8, 23, 59),
        ).sessionCount,
        1,
      );
      expect(
        ActivityIntensity.activityFor(activity, DateTime(2026, 10, 9)).isEmpty,
        isTrue,
      );
    });
  });
}
