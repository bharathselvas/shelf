import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/services/activity_intensity.dart';
import '../../../session/presentation/session_display.dart';

/// One month of reading activity, as a calendar-shaped heatmap.
///
/// The shape is a month, not a year: seven weekday columns, Monday first, and
/// one row per week. Each cell is a small rounded square whose fill is the
/// day's reading intensity, on the absolute scale defined by
/// [ActivityIntensity] — so a colour means the same amount of reading on every
/// month, and paging back through history never re-scales the ramp.
///
/// Days outside the month are not drawn. The grid starts on the Monday of the
/// week containing the 1st and ends on the Sunday of the week containing the
/// last day, so every cell is a real date in a real weekday position.
class MonthlyActivityHeatmap extends StatelessWidget {
  /// Per-day totals. Days with no reading may be omitted.
  final List<DailyReadingActivity> activity;

  /// The month to show.
  final DateTime month;

  /// The reader's current local time, used to mark "today".
  final DateTime nowLocal;

  /// The day the reader tapped, highlighted.
  final DateTime? selectedDay;

  /// Invoked with the tapped local day, whether or not it had reading.
  final void Function(DateTime day, DailyReadingActivity activity)? onDayTap;

  const MonthlyActivityHeatmap({
    super.key,
    required this.activity,
    required this.month,
    required this.nowLocal,
    this.selectedDay,
    this.onDayTap,
  });

  /// The heatmap's own geometry.
  ///
  /// A contribution graph reads as a field of small squares, so the cells are
  /// compact and the gaps between them are tight. The weekday header and the
  /// grid are laid out from the *same* numbers, which is what keeps every
  /// letter over the column it belongs to.
  static const double _cellGap = 3;

  /// The gap between the weekday header and the grid.
  static const double _headerGap = 3;

  /// Smallest and largest a cell may be.
  ///
  /// The lower bound keeps a cell tappable on a very narrow phone; the upper
  /// bound stops the grid from growing into a calendar of big buttons on a wide
  /// screen, which is what it was doing.
  static const double _minCell = 16;
  static const double _maxCell = 26;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final byKey = {for (final day in activity) day.key: day};

    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;

    // Pad the leading edge back to Monday so every column is a real week, and
    // the trailing edge forward to Sunday so the last row is complete.
    final leadingBlanks = first.weekday - 1;
    final leading = first.subtract(Duration(days: leadingBlanks));
    final cellCount = leadingBlanks + daysInMonth;
    final rows = (cellCount / 7).ceil();

    final monthDays = activity
        .where((d) => d.date.year == month.year && d.date.month == month.month)
        .toList();
    final activeDays = monthDays.where((d) => !d.isEmpty).length;
    final monthMinutes = monthDays.fold<int>(
      0,
      (sum, d) => sum + d.readingDuration.inMinutes,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // The cells are sized from the space available, then capped: a
        // contribution graph is a field of small squares, not a calendar of
        // buttons, and letting the cells grow to fill a wide screen is what
        // made the card so tall.
        final cell = ((constraints.maxWidth - _cellGap * 6) / 7).clamp(
          _minCell.toDouble(),
          _maxCell,
        );
        final gridWidth = cell * 7 + _cellGap * 6;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The calendar is centred and sized from the space available; the
            // legend below it spans the full width, because it is a caption
            // on the whole month rather than part of the grid.
            Center(
              child: SizedBox(
                width: gridWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _WeekdayLabels(c: c, cell: cell),
                    const SizedBox(height: _headerGap),
                    for (var row = 0; row < rows; row++)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: row == rows - 1 ? 0 : _cellGap,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var col = 0; col < 7; col++) ...[
                              if (col > 0) const SizedBox(width: _cellGap),
                              Builder(
                                builder: (context) {
                                  final index = row * 7 + col;
                                  final inMonth =
                                      index >= leadingBlanks &&
                                      index < leadingBlanks + daysInMonth;
                                  final date = leading.add(
                                    Duration(days: index),
                                  );
                                  if (!inMonth) {
                                    // A leading or trailing position: keep
                                    // the grid's shape without drawing a
                                    // date that is not in this month.
                                    return SizedBox(width: cell, height: cell);
                                  }
                                  return SizedBox(
                                    width: cell,
                                    height: cell,
                                    child: _DayCell(
                                      date: date,
                                      nowLocal: nowLocal,
                                      activity: byKey[localDayKey(date)],
                                      isToday:
                                          localDayKey(date) ==
                                          localDayKey(nowLocal),
                                      selected:
                                          selectedDay != null &&
                                          localDayKey(selectedDay!) ==
                                              localDayKey(date),
                                      onTap: onDayTap,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _Legend(c: c, activeDays: activeDays, monthMinutes: monthMinutes),
          ],
        );
      },
    );
  }
}

/// The weekday header. Monday first, laid out on the grid's own columns so
/// every letter sits over the column it names.
class _WeekdayLabels extends StatelessWidget {
  final ShelfColors c;
  final double cell;

  const _WeekdayLabels({required this.c, required this.cell});

  @override
  Widget build(BuildContext context) {
    const initials = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < initials.length; i++) ...[
          if (i > 0) const SizedBox(width: MonthlyActivityHeatmap._cellGap),
          SizedBox(
            width: cell,
            child: Center(
              child: Text(
                initials[i],
                style: AppTextStyles.labelSmall.copyWith(
                  color: c.inkTertiary,
                  fontSize: 10,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One day: a small rounded square whose fill is the day's intensity.
///
/// The day number is shown when it fits the cell at the reader's current text
/// scale. At a large scale the numbers are dropped rather than shrunk, so the
/// text is never made smaller than the reader asked for; the date is still
/// available from the tooltip, the semantics and the selected-day detail.
class _DayCell extends StatelessWidget {
  final DateTime date;
  final DateTime nowLocal;
  final DailyReadingActivity? activity;
  final bool isToday;
  final bool selected;
  final void Function(DateTime day, DailyReadingActivity activity)? onTap;

  const _DayCell({
    required this.date,
    required this.nowLocal,
    required this.activity,
    required this.isToday,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final hasReading = activity != null && !activity!.isEmpty;
    final level = hasReading
        ? ActivityIntensity.level(activity!.readingDuration)
        : 0;
    // Band 0 is "no reading", and it is a real colour in the ramp: filling the
    // empty cells with it is what makes the grid read as one coherent calendar
    // rather than a scatter of marks.
    final fill = c.heatScale[level];

    // The reference clock is the reader's, not the wall clock's: a label that
    // gains or loses a year depending on the device's date is a label that
    // cannot be tested and is occasionally wrong.
    final description = hasReading
        ? '${formatSessionDay(date, localNow: nowLocal)}: '
              '${formatSessionDuration(activity!.readingDuration)}, '
              '${activity!.pagesRead} pages across '
              '${activity!.sessionCount} '
              '${activity!.sessionCount == 1 ? 'session' : 'sessions'}'
        : '${formatSessionDay(date, localNow: nowLocal)}: no reading';

    final cell = InkWell(
      key: ValueKey('heatmap-day-${localDayKey(date)}'),
      onTap: onTap == null
          ? null
          : () => onTap!(date, activity ?? DailyReadingActivity.empty(date)),
      // A restrained radius: these are heatmap squares, not calendar buttons.
      borderRadius: BorderRadius.circular(AppRadii.xs),
      child: Container(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadii.xs),
          border: selected
              ? Border.all(color: c.primary, width: 2)
              : isToday
              ? Border.all(color: c.inkSecondary, width: 1.5)
              : null,
        ),
        child: _DayNumber(
          date: date,
          hasReading: hasReading,
          isToday: isToday,
          level: level,
        ),
      ),
    );

    // A tooltip per cell would mean dozens of overlay entries in a month; the
    // selected-day panel below the grid carries the same figures in full, and
    // every cell carries its description to a screen reader either way.
    return Semantics(
      button: onTap != null,
      selected: selected,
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

/// The day number, shown only when it fits the cell at the current text scale.
class _DayNumber extends StatelessWidget {
  final DateTime date;
  final bool hasReading;
  final bool isToday;
  final int level;

  const _DayNumber({
    required this.date,
    required this.hasReading,
    required this.isToday,
    required this.level,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // Above this the number cannot be shown without being shrunk below the
    // reader's chosen size, so the cell stays a plain intensity square.
    if (scale > 1.35) return const SizedBox.shrink();

    return Center(
      child: Text(
        '${date.day}',
        style: AppTextStyles.bodySmall.copyWith(
          fontSize: 10,
          height: 1,
          fontWeight: hasReading || isToday ? FontWeight.w700 : FontWeight.w500,
          // The number has to stay readable on an empty cell and on every one
          // of the five intensity fills. The ink therefore comes from the
          // theme, chosen per fill: white clears AA on the dark fills but fails
          // it on the light ones, and the dark palette runs the ramp in the
          // opposite direction.
          color: hasReading ? c.heatInkFor(level) : c.ink,
        ),
      ),
    );
  }
}

/// The compact intensity legend, plus how much reading the month holds.
///
/// The swatches are the ramp the grid actually uses, band 0 included, so
/// "Less" is the colour of a day with no reading and "More" is the top band.
class _Legend extends StatelessWidget {
  final ShelfColors c;
  final int activeDays;
  final int monthMinutes;

  const _Legend({
    required this.c,
    required this.activeDays,
    required this.monthMinutes,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Reading minutes per day: ${ActivityIntensity.scaleDescription}.',
      child: Row(
        children: [
          Expanded(
            child: Text(
              activeDays == 0
                  ? 'No reading recorded in this month'
                  : '$activeDays active ${activeDays == 1 ? 'day' : 'days'}'
                        '${monthMinutes > 0 ? ' · $monthMinutes min' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            'Less',
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          ),
          const SizedBox(width: 4),
          for (final color in c.heatScale)
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(right: 2),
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
    );
  }
}
