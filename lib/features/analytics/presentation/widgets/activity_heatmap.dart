import 'package:flutter/material.dart';

import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../session/presentation/session_display.dart';

/// GitHub-style activity heatmap driven entirely by real reading sessions.
///
/// The metric is **total reading minutes per local day**, and the intensity
/// bands are fixed and absolute — not scaled to the reader's best day — so a
/// colour always means the same amount of reading:
///
/// | band | minutes | meaning |
/// |------|---------|---------|
/// | 0    | 0       | no reading |
/// | 1    | 1–15    | light     |
/// | 2    | 16–30   | moderate  |
/// | 3    | 31–60   | heavy     |
/// | 4    | 60+     | highest   |
///
/// Absolute bands matter: a relative scale would make a reader with one
/// 12-minute session show it as their "busiest ever", which reads as progress
/// the data does not support. Days with no session are excluded from
/// [activityByKey] by the repository, and rendered as the empty colour here.
class ActivityHeatmap extends StatelessWidget {
  /// Per-day totals. Days with no reading may be omitted.
  final List<DailyReadingActivity> activity;

  /// First day shown (inclusive).
  final DateTime from;

  /// Last day shown (inclusive).
  final DateTime to;

  /// Invoked with the tapped local day, whether or not it had reading.
  final void Function(DateTime day, DailyReadingActivity? activity)? onDayTap;

  /// Day currently selected, highlighted with an outline.
  final DateTime? selectedDay;

  const ActivityHeatmap({
    super.key,
    required this.activity,
    required this.from,
    required this.to,
    this.onDayTap,
    this.selectedDay,
  });

  /// Minutes → intensity band. The single definition of the scale.
  static int levelFor(Duration readingTime) {
    final minutes = readingTime.inMinutes;
    if (minutes <= 0) return 0;
    if (minutes <= 15) return 1;
    if (minutes <= 30) return 2;
    if (minutes <= 60) return 3;
    return 4;
  }

  /// Human label for a level, for the legend and for accessibility.
  static String labelForLevel(int level) => switch (level) {
    0 => 'No reading',
    1 => 'Up to 15 minutes',
    2 => '16 to 30 minutes',
    3 => '31 to 60 minutes',
    _ => 'More than 60 minutes',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final byKey = {
      for (final day in activity) day.key: day,
    };

    // Align to whole Monday-based weeks so each column is a week.
    final firstDay = DateTime(from.year, from.month, from.day);
    final gridStart = firstDay.subtract(Duration(days: firstDay.weekday - 1));
    final lastDay = DateTime(to.year, to.month, to.day);
    final gridEnd = lastDay.add(Duration(days: 7 - lastDay.weekday));
    final weekCount = (gridEnd.difference(gridStart).inDays ~/ 7) + 1;

    final activeDays = activity.where((day) => !day.isEmpty).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Day gutter: M / W / F / S.
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(
                children: [
                  for (var day = 0; day < 7; day++) ...[
                    // M / W / F / S gutter, one label every other row, as in
                    // the design. Each label is positioned by the same fixed
                    // cell height the grid uses, so the two stay aligned.
                    if (day == 1 || day == 3 || day == 5)
                      SizedBox(
                        height: 12,
                        child: Text(
                          _weekdayInitials[day],
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: c.inkTertiary,
                          ),
                        ),
                      ),
                    const SizedBox(height: 3),
                  ],
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Size the cells to the available width so the grid fits any
                  // screen without horizontal scrolling or overflow.
                  const gap = 3.0;
                  final cell =
                      ((constraints.maxWidth - (weekCount - 1) * gap) / weekCount)
                          .clamp(6.0, 14.0);
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: List.generate(weekCount, (week) {
                      return Column(
                        children: List.generate(7, (weekday) {
                          final date = gridStart.add(
                            Duration(days: week * 7 + weekday),
                          );
                          final inRange =
                              !date.isBefore(firstDay) && !date.isAfter(lastDay);
                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: weekday == 6 ? 0 : gap,
                            ),
                            child: _Cell(
                              date: date,
                              inRange: inRange,
                              size: cell,
                              activity: byKey[localDayKey(date)],
                              selected:
                                  selectedDay != null &&
                                  localDayKey(selectedDay!) ==
                                      localDayKey(date),
                              colors: c,
                              onTap: onDayTap,
                            ),
                          );
                        }),
                      );
                    }),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                activeDays == 0
                    ? 'No reading recorded in this period'
                    : '$activeDays active ${activeDays == 1 ? 'day' : 'days'}',
                style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
              ),
            ),
            Text(
              'Less',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
            const SizedBox(width: 4),
            for (final color in c.heatScale)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            Text(
              'More',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ],
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  final DateTime date;
  final bool inRange;
  final double size;
  final DailyReadingActivity? activity;
  final bool selected;
  final ShelfColors colors;
  final void Function(DateTime, DailyReadingActivity?)? onTap;

  const _Cell({
    required this.date,
    required this.inRange,
    required this.size,
    required this.activity,
    required this.selected,
    required this.colors,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasReading = activity != null && !activity!.isEmpty;
    final level = hasReading
        ? ActivityHeatmap.levelFor(activity!.readingDuration)
        : 0;
    final fill = hasReading
        ? colors.heatScale[level]
        : colors.heatEmpty;

    final description = hasReading
        ? '${formatSessionDay(date)}: '
            '${formatSessionDuration(activity!.readingDuration)}, '
            '${activity!.pagesRead} pages across '
            '${activity!.sessionCount} sessions'
        : '${formatSessionDay(date)}: no reading';

    final cell = InkWell(
      key: ValueKey('heatmap-day-${localDayKey(date)}'),
      onTap: onTap == null ? null : () => onTap!(date, activity),
      borderRadius: BorderRadius.circular(2),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: inRange ? fill : colors.track.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(2),
          border: selected
              ? Border.all(color: colors.ink, width: 1.5)
              : null,
        ),
      ),
    );

    // A Tooltip per cell would mean thousands of overlay entries in a year-long
    // grid, so only days that actually have reading get one. Every cell still
    // carries the same description to a screen reader via [Semantics].
    return Semantics(
      button: onTap != null,
      label: description,
      child: hasReading
          ? Tooltip(
              message: description,
              waitDuration: const Duration(milliseconds: 400),
              child: cell,
            )
          : cell,
    );
  }
}

/// Monday-first weekday initials, indexed by [DateTime.weekday] - 1.
const _weekdayInitials = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];