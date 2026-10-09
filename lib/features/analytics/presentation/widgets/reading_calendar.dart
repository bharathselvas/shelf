import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../session/presentation/session_display.dart';
import 'activity_heatmap.dart';

/// A monthly reading calendar built from real per-day reading totals.
///
/// Every day with recorded reading shows a filled cell; days with none are
/// genuinely empty. There is no decorative data anywhere: a blank month means
/// no sessions were recorded, not that the widget failed to render.
///
/// Month and year boundaries, and the trailing days of the previous/next month
/// used to pad the grid, are handled by construction — the grid is always
/// whole Monday-based weeks. All grouping is on local dates.
class ReadingCalendar extends StatelessWidget {
  /// Any month visible in [month]; only the one matching [month] is used, so
  /// callers may pass the whole visible range and still get one clean month.
  final List<DailyReadingActivity> activity;

  /// The month to display.
  final DateTime month;

  /// The reader's current local time, used to bound the date picker and to mark
  /// "today".
  final DateTime nowLocal;

  /// Days outside [month] are tappable and reported, so a reader can move
  /// through the calendar from the padded cells too.
  final void Function(DateTime day, DailyReadingActivity? activity)? onDayTap;

  /// When set, the day's sessions are listed beneath the calendar.
  final List<ReadingSession>? selectedSessions;

  /// Book titles keyed by id, for the selected-day session list.
  final Map<String, String> bookTitles;

  final DateTime? selectedDay;

  const ReadingCalendar({
    super.key,
    required this.activity,
    required this.month,
    required this.nowLocal,
    this.onDayTap,
    this.selectedSessions,
    this.bookTitles = const {},
    this.selectedDay,
  });

  /// Local midnight on the first of [month].
  DateTime get _firstOfMonth => DateTime(month.year, month.month);

  DateTime get _daysInMonth =>
      DateTime(month.year, month.month + 1, 0);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final byKey = {for (final day in activity) day.key: day};

    final first = _firstOfMonth;
    final daysInMonth = _daysInMonth.day;
    // Pad the leading edge back to Monday so every column is a real week.
    final leadingBlanks = first.weekday - 1;
    final leading = first.subtract(Duration(days: leadingBlanks));
    final cellCount = leadingBlanks + daysInMonth;
    final rows = (cellCount / 7).ceil();

    final monthTotal = activity
        .where(
          (d) => d.date.year == month.year && d.date.month == month.month,
        )
        .fold<int>(0, (sum, d) => sum + d.pagesRead);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${_monthNames[month.month - 1]} ${month.year}',
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const Spacer(),
            Text(
              monthTotal == 0
                  ? 'No reading this month'
                  : '$monthTotal pages this month',
              style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            for (final initial in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(
                    initial,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: c.inkTertiary,
                      fontSize: 10,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (var row = 0; row < rows; row++)
          Padding(
            padding: EdgeInsets.only(bottom: row == rows - 1 ? 0 : 4),
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final index = row * 7 + col;
                        final date = leading.add(Duration(days: index));
                        final inMonth =
                            date.month == month.month &&
                            date.year == month.year;
                        if (!inMonth &&
                            (index < leadingBlanks ||
                                index >= leadingBlanks + daysInMonth)) {
                          return const SizedBox(height: 40);
                        }
                        return _DayCell(
                          date: date,
                          inMonth: inMonth,
                          activity: byKey[localDayKey(date)],
                          isToday:
                              localDayKey(date) == localDayKey(nowLocal),
                          selected: selectedDay != null &&
                              localDayKey(selectedDay!) ==
                                  localDayKey(date),
                          onTap: onDayTap,
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        if (selectedSessions != null) ...[
          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.md),
          _SelectedDayDetail(
            day: selectedDay,
            sessions: selectedSessions!,
            bookTitles: bookTitles,
          ),
        ],
      ],
    );
  }

  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
}

class _DayCell extends StatelessWidget {
  final DateTime date;
  final bool inMonth;
  final DailyReadingActivity? activity;
  final bool isToday;
  final bool selected;
  final void Function(DateTime, DailyReadingActivity?)? onTap;

  const _DayCell({
    required this.date,
    required this.inMonth,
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
        ? ActivityHeatmap.levelFor(activity!.readingDuration)
        : 0;

    final description = hasReading
        ? '${formatSessionDay(date)}: '
            '${formatSessionDuration(activity!.readingDuration)}, '
            '${activity!.pagesRead} pages'
        : '${formatSessionDay(date)}: no reading';

    return Semantics(
      button: true,
      selected: selected,
      label: description,
      child: InkWell(
        // Stable identity for a calendar day, so tests and any future
        // scroll-to behaviour can address a date rather than a text string.
        key: ValueKey('calendar-day-${localDayKey(date)}'),
        onTap: onTap == null ? null : () => onTap!(date, activity),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          height: 40,
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color: hasReading ? c.heatScale[level] : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: selected
                ? Border.all(color: c.primary, width: 1.5)
                : isToday
                ? Border.all(color: c.border, width: 1)
                : null,
          ),
          child: Center(
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: hasReading || isToday
                    ? FontWeight.w700
                    : FontWeight.w500,
                // The number must stay readable on both an empty cell and any
                // of the five intensity fills, so its colour is fixed per
                // intensity band rather than inherited from the fill.
                color: !inMonth
                    ? c.inkTertiary
                    : hasReading && level >= 3
                    ? Colors.white
                    : c.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The sessions recorded on the selected day.
///
/// Shows the exact same figures the day cell summarised, so tapping a day can
/// never reveal something different from what the cell claimed.
class _SelectedDayDetail extends StatelessWidget {
  final DateTime? day;
  final List<ReadingSession> sessions;
  final Map<String, String> bookTitles;

  const _SelectedDayDetail({
    required this.day,
    required this.sessions,
    required this.bookTitles,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (day == null) {
      return Text(
        'Tap a day to see what you read.',
        style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
      );
    }
    if (sessions.isEmpty) {
      return Row(
        children: [
          Icon(Icons.event_busy_outlined, size: 18, color: c.inkTertiary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'No reading recorded on ${formatSessionDay(day!)}.',
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
          ),
        ],
      );
    }

    final pages = sessions.fold(0, (sum, s) => sum + s.pagesRead);
    final minutes = sessions.fold(0, (sum, s) => sum + s.duration.inMinutes);
    final bookIds = sessions.map((s) => s.bookId).toSet().toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatSessionDay(day!),
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${sessions.length} ${sessions.length == 1 ? 'session' : 'sessions'} · '
          '${_formatMinutes(minutes)} · $pages pages',
          style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final session in sessions)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.menu_book_outlined, size: 14, color: c.inkTertiary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${bookTitles[session.bookId] ?? 'Removed book'} — '
                    '${formatSessionDuration(session.duration)} · '
                    '${formatSessionPages(session.pagesRead)}',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (bookIds.length > 1)
          Text(
            '${bookIds.length} books read',
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          ),
      ],
    );
  }

  static String _formatMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}