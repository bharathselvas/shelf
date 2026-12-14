import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/services/analytics_selector.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';

void main() {
  group('month chart axis', () {
    test('marks days weekly instead of a letter under every bar', () {
      final labels = [
        for (var d = 1; d <= 31; d++)
          axisLabelFor(AnalyticsPeriodView.month, DateTime(2026, 10, d)),
      ].where((l) => l.isNotEmpty).toList();
      expect(labels, ['1', '8', '15', '22', '29']);
    });

    test('a screen reader hears the full date for every bar', () {
      expect(
        spokenLabelFor(AnalyticsPeriodView.month, DateTime(2026, 10, 2)),
        'Friday, October 2',
      );
      expect(
        spokenLabelFor(AnalyticsPeriodView.year, DateTime(2026, 3)),
        'March 2026',
      );
    });
  });

  test('week and year axes keep their short names', () {
    expect(
      axisLabelFor(AnalyticsPeriodView.week, DateTime(2026, 10, 5)),
      'Mon',
    );
    expect(axisLabelFor(AnalyticsPeriodView.year, DateTime(2026, 3)), 'Mar');
  });
}
