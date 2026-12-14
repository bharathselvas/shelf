import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/features/profile/presentation/widgets/reading_heatmap.dart';

/// Weeks as columns of seven days, Monday first, starting on [start].
List<List<DateTime?>> _weeks(DateTime start, int count) => [
  for (var w = 0; w < count; w++)
    [for (var d = 0; d < 7; d++) start.add(Duration(days: w * 7 + d))],
];

void main() {
  test('each month is labelled exactly once, above its 1st', () {
    // Mon 2026-06-01 through five months of weeks.
    final matrix = _weeks(DateTime(2026, 6, 1), 21);
    final labels = monthLabelColumns(matrix);
    final months = labels.map((l) => l.$2.month).toList();
    expect(months, [6, 7, 8, 9, 10]);
    expect(months.toSet().length, months.length, reason: 'no duplicates');
    for (final (week, month) in labels) {
      expect(
        matrix[week].any((d) => d!.day == 1 && d.month == month.month),
        isTrue,
      );
    }
  });

  test('a partial first month is labelled unless the next one is close', () {
    // Starts Mon 2026-06-15: June is partial, July starts in week 2 → clash.
    final close = monthLabelColumns(_weeks(DateTime(2026, 6, 15), 8));
    expect(close.first.$2.month, 7);
    // Starts Mon 2026-05-04: May is partial and June 1 is four weeks on.
    final far = monthLabelColumns(_weeks(DateTime(2026, 5, 4), 8));
    expect(far.first, (0, DateTime(2026, 5, 4)));
  });
}
