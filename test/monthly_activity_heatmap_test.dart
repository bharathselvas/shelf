import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/features/analytics/presentation/widgets/monthly_activity_heatmap.dart';

/// The monthly heatmap's calendar behaviour.
///
/// The grid is Monday-first and shaped like the month it shows: the first day
/// sits in the column of its own weekday, the last week is completed with
/// trailing blanks, and every cell is a real date.
void main() {
  final now = DateTime(2026, 10, 8, 21);

  Widget wrap(
    List<DailyReadingActivity> activity,
    DateTime month, {
    DateTime? selectedDay,
    void Function(DateTime day, DailyReadingActivity activity)? onDayTap,
    double textScale = 1.0,
  }) {
    return MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: MonthlyActivityHeatmap(
            activity: activity,
            month: month,
            nowLocal: now,
            selectedDay: selectedDay,
            onDayTap: onDayTap,
          ),
        ),
      ),
    );
  }

  /// The keys of the day cells that were drawn, in widget order.
  List<String> cellKeys(WidgetTester tester) {
    final keys = <String>[];
    for (final element in find.byType(InkWell).evaluate()) {
      final key = (element.widget as InkWell).key;
      if (key is ValueKey<String>) {
        if (key.value.startsWith('heatmap-day-')) keys.add(key.value);
      }
    }
    return keys;
  }

  group('the grid follows the month', () {
    testWidgets('draws every day of a 31-day month', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2026, 10)));
      await tester.pumpAndSettle();
      expect(cellKeys(tester), hasLength(31));
    });

    testWidgets('draws every day of a 30-day month', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2026, 9)));
      await tester.pumpAndSettle();
      expect(cellKeys(tester), hasLength(30));
    });

    testWidgets('draws every day of a 28-day February', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2027, 2)));
      await tester.pumpAndSettle();
      expect(cellKeys(tester), hasLength(28));
    });

    testWidgets('draws every day of a 29-day leap February', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2028, 2)));
      await tester.pumpAndSettle();
      expect(cellKeys(tester), hasLength(29));
    });

    testWidgets('draws every day of a 31-day December', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2026, 12)));
      await tester.pumpAndSettle();
      expect(cellKeys(tester), hasLength(31));
    });
  });

  group('weekday alignment', () {
    /// The column layout of the grid, taken from the weekday header.
    ///
    /// The header's seven labels sit in the same seven columns as the grid, so
    /// they are the reference the cells are measured against.
    ({double first, double width}) gridColumns(WidgetTester tester) {
      final labels = find
          .byType(Text)
          .evaluate()
          .where((e) {
            final data = (e.widget as Text).data;
            return data == 'M' || data == 'T' || data == 'W';
          })
          .toList();
      // The header's M, T and W, in order.
      final header = labels.take(3).toList();
      final m = tester.getCenter(find.byWidget(header[0].widget)).dx;
      final t = tester.getCenter(find.byWidget(header[1].widget)).dx;
      return (first: m, width: t - m);
    }

    /// The column index (0 = Monday) a cell sits in.
    int columnOf(
      WidgetTester tester,
      String key,
      ({double first, double width}) columns,
    ) {
      final centre = tester.getCenter(find.byKey(ValueKey(key))).dx;
      return ((centre - columns.first) / columns.width).round();
    }

    testWidgets('puts the 1st in the column of its own weekday', (
      tester,
    ) async {
      // 1 October 2026 is a Thursday, so it is the fourth Monday-first column.
      await tester.pumpWidget(wrap(const [], DateTime(2026, 10)));
      await tester.pumpAndSettle();

      final columns = gridColumns(tester);
      expect(
        columnOf(tester, 'heatmap-day-2026-10-01', columns),
        DateTime(2026, 10, 1).weekday - 1,
      );
    });

    testWidgets('a month starting on a Monday starts in the first column', (
      tester,
    ) async {
      // 1 June 2026 is a Monday.
      await tester.pumpWidget(wrap(const [], DateTime(2026, 6)));
      await tester.pumpAndSettle();

      final columns = gridColumns(tester);
      expect(columnOf(tester, 'heatmap-day-2026-06-01', columns), 0);
    });

    testWidgets('a month starting on a Sunday starts in the last column', (
      tester,
    ) async {
      // 1 February 2026 is a Sunday, so it is the seventh column.
      await tester.pumpWidget(wrap(const [], DateTime(2026, 2)));
      await tester.pumpAndSettle();

      final columns = gridColumns(tester);
      expect(columnOf(tester, 'heatmap-day-2026-02-01', columns), 6);
    });

    testWidgets('a leap February still aligns', (tester) async {
      // 1 February 2028 is a Tuesday.
      await tester.pumpWidget(wrap(const [], DateTime(2028, 2)));
      await tester.pumpAndSettle();

      final columns = gridColumns(tester);
      expect(
        columnOf(tester, 'heatmap-day-2028-02-01', columns),
        DateTime(2028, 2, 1).weekday - 1,
      );
    });

    testWidgets('every day sits in the column of its own weekday', (
      tester,
    ) async {
      for (final month in [
        DateTime(2026, 2),
        DateTime(2026, 6),
        DateTime(2026, 10),
        DateTime(2027, 2),
        DateTime(2028, 2),
      ]) {
        await tester.pumpWidget(wrap(const [], month));
        await tester.pumpAndSettle();

        final columns = gridColumns(tester);
        for (final key in cellKeys(tester)) {
          final date = DateTime.parse(key.replaceFirst('heatmap-day-', ''));
          expect(
            columnOf(tester, key, columns),
            date.weekday - 1,
            reason: '$date is in the wrong column',
          );
        }
      }
    });

    testWidgets('leading positions are blank, not days of another month', (
      tester,
    ) async {
      // The brief asks for *blank* leading positions, so no cell is drawn for
      // the days of the previous month.
      await tester.pumpWidget(wrap(const [], DateTime(2026, 10)));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('heatmap-day-2026-09-28')),
        findsNothing,
        reason: 'the days before the 1st are blank positions, not cells',
      );
      expect(cellKeys(tester).first, 'heatmap-day-2026-10-01');
    });

    testWidgets('the last week is completed with blank positions', (
      tester,
    ) async {
      // 31 October 2026 is a Saturday, so the final week holds 26–31 October
      // and the Sunday column is blank.
      await tester.pumpWidget(wrap(const [], DateTime(2026, 10)));
      await tester.pumpAndSettle();

      final columns = gridColumns(tester);
      final cells = find.byType(InkWell).evaluate().toList();
      final lastRowTop = cells
          .map((e) => tester.getTopLeft(find.byWidget(e.widget)).dy)
          .reduce((a, b) => a > b ? a : b);
      final lastRow = cells
          .where((e) =>
              (tester.getTopLeft(find.byWidget(e.widget)).dy - lastRowTop)
                  .abs() <
              1)
          .toList();

      expect(lastRow, hasLength(6), reason: '26 to 31 October only');
      for (final cell in lastRow) {
        final key = (cell.widget as InkWell).key as ValueKey<String>;
        expect(
          columnOf(tester, key.value, columns),
          lessThan(6),
          reason: 'the Sunday column is a blank position',
        );
      }
    });
  });

  group('activity rendering', () {
    testWidgets('a day with reading is drawn, an empty day is still a cell', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          [
            DailyReadingActivity(
              date: DateTime(2026, 10, 8),
              sessionCount: 1,
              pagesRead: 20,
              readingDuration: const Duration(minutes: 40),
            ),
          ],
          DateTime(2026, 10),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('heatmap-day-2026-10-08')), findsOneWidget);
      expect(find.byKey(const ValueKey('heatmap-day-2026-10-09')), findsOneWidget);
    });

    testWidgets('an inactive month says so honestly', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2026, 10)));
      await tester.pumpAndSettle();
      expect(find.text('No reading recorded in this month'), findsOneWidget);
    });

    testWidgets('the legend reports the active days and the ramp', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          [
            DailyReadingActivity(
              date: DateTime(2026, 10, 8),
              sessionCount: 1,
              pagesRead: 20,
              readingDuration: const Duration(minutes: 40),
            ),
          ],
          DateTime(2026, 10),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('1 active day'), findsWidgets);
      // The legend's ramp runs from "no reading" to the top band.
      expect(find.text('Less'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
    });
  });

  group('tapping a day', () {
    testWidgets('reports the day and its activity', (tester) async {
      DateTime? tapped;
      DailyReadingActivity? received;
      await tester.pumpWidget(
        wrap(
          [
            DailyReadingActivity(
              date: DateTime(2026, 10, 8),
              sessionCount: 1,
              pagesRead: 20,
              readingDuration: const Duration(minutes: 40),
            ),
          ],
          DateTime(2026, 10),
          onDayTap: (day, activity) {
            tapped = day;
            received = activity;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('heatmap-day-2026-10-08')));
      await tester.pumpAndSettle();

      expect(tapped, DateTime(2026, 10, 8));
      expect(received!.sessionCount, 1);
      expect(received!.pagesRead, 20);
    });

    testWidgets('an inactive day is reported with empty activity', (
      tester,
    ) async {
      DateTime? tapped;
      DailyReadingActivity? received;
      await tester.pumpWidget(
        wrap(
          const [],
          DateTime(2026, 10),
          onDayTap: (day, activity) {
            tapped = day;
            received = activity;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('heatmap-day-2026-10-09')));
      await tester.pumpAndSettle();

      expect(tapped, DateTime(2026, 10, 9));
      expect(received!.isEmpty, isTrue);
    });
  });

  group('accessibility', () {
    testWidgets('every day cell announces its date and its activity', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrap(
          [
            DailyReadingActivity(
              date: DateTime(2026, 10, 8),
              sessionCount: 2,
              pagesRead: 20,
              readingDuration: const Duration(minutes: 40),
            ),
          ],
          DateTime(2026, 10),
          onDayTap: (day, activity) {},
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(
          RegExp(r'Oct 8: .*40 min.*20 pages.*2 sessions'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Oct 9: no reading')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('layout', () {
    testWidgets('does not overflow at 200% text scale', (tester) async {
      await tester.pumpWidget(wrap(const [], DateTime(2026, 10), textScale: 2.0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('does not overflow on a narrow screen', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(354, 800);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const [], DateTime(2026, 10)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
