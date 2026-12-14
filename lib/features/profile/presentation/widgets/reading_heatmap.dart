import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_text_styles.dart';
import '../../../../../core/theme/shelf_colors.dart';
import '../../../../../domain/models/reading_session.dart';
import '../../../../../domain/models/shelf_book.dart';
import '../../../../../domain/services/reading_heatmap.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_dialogs.dart';

class ReadingHeatmap extends StatefulWidget {
  const ReadingHeatmap({
    super.key,
    required this.sessions,
    required this.library,
    required this.now,
    required this.goalMinutes,
    this.onStart,
    this.firstYear,
  });

  /// The earliest year the selector offers, even without reading in it.
  final int? firstYear;

  final List<ReadingSession> sessions;
  final List<ShelfBook> library;
  final DateTime now;
  final int goalMinutes;
  final VoidCallback? onStart;

  @override
  State<ReadingHeatmap> createState() => _ReadingHeatmapState();
}

class _ReadingHeatmapState extends State<ReadingHeatmap> {
  late int _year;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _year = widget.now.year;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final buckets = bucketMinutesByDay(widget.sessions);
    final today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    final isCurrentYear = _year == widget.now.year;
    final matrix = isCurrentYear
        ? buildRecentWeekMatrix(endDate: today)
        : buildWeekMatrix(year: _year);
    final yearStart = DateTime(_year);
    final activeDays = buckets.entries.where((entry) {
      final day = DateTime.parse(entry.key);
      return day.year == _year && entry.value > 0;
    }).length;
    final totalDays = DateTime(_year + 1).difference(yearStart).inDays;
    final summary = totalDays == 0 ? 0 : (activeDays * 100 / totalDays).round();
    final yearBuckets = {
      for (final entry in buckets.entries)
        if (DateTime.parse(entry.key).year == _year) entry.key: entry.value,
    };
    final streaks = computeStreaks(
      yearBuckets,
      isCurrentYear ? today : DateTime(_year, 12, 31),
    );

    // Back to the first year with reading, or the year the reader joined.
    final years = heatmapYears([
      ...buckets.entries.where((e) => e.value > 0).map((e) => e.key),
      if (widget.firstYear != null) '${widget.firstYear}',
    ], widget.now.year);
    final scaleMax = heatScaleMax(yearBuckets.values);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A Wrap, so the selector drops below the title at large text.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              children: [
                Text(
                  'Reading activity',
                  style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
                ),
                Semantics(
                  button: true,
                  label: 'Year $_year. Change year',
                  excludeSemantics: true,
                  onTap: () => _pickYear(years),
                  child: TextButton.icon(
                    key: const ValueKey('heatmap-year'),
                    onPressed: () => _pickYear(years),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(AppIcons.chevronUpChevronDown, size: 16),
                    label: Text('$_year'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 142,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Outside the scroll view, so the day names stay put.
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      for (var row = 0; row < 7; row++)
                        if (row == 0 || row == 2 || row == 4)
                          SizedBox(
                            height: 17,
                            child: Text(
                              const ['M', '', 'W', '', 'F', '', ''][row],
                              style: AppTextStyles.labelSmall.copyWith(
                                color: c.inkSecondary,
                                fontSize: 9,
                              ),
                            ),
                          )
                        else
                          const SizedBox(height: 17),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: matrix.length * 17,
                          height: 20,
                          child: Stack(
                            children: [
                              for (final (week, month) in monthLabelColumns(
                                matrix,
                                include: (day) =>
                                    isCurrentYear || day.year == _year,
                              ))
                                Positioned(
                                  left: week * 17,
                                  top: 0,
                                  child: Text(
                                    DateFormat.MMM().format(month),
                                    style: AppTextStyles.labelSmall.copyWith(
                                      color: c.inkSecondary,
                                      fontSize: 9,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) {
                            final week = (details.localPosition.dx / 17)
                                .floor();
                            final row = (details.localPosition.dy / 17).floor();
                            if (week < 0 ||
                                week >= matrix.length ||
                                row < 0 ||
                                row >= 7) {
                              return;
                            }
                            final day = matrix[week][row];
                            if (day == null || day.isAfter(today)) return;
                            _showTooltipAndSheet(
                              context,
                              day,
                              buckets[heatmapDayKey(day)] ?? 0,
                            );
                          },
                          child: RepaintBoundary(
                            child: CustomPaint(
                              key: const ValueKey('reading-heatmap-canvas'),
                              size: Size(matrix.length * 17, 119),
                              painter: _ReadingHeatmapPainter(
                                matrix: matrix,
                                buckets: buckets,
                                today: today,
                                scaleMax: scaleMax,
                                colors: c,
                                onDaySelected: (day, minutes) =>
                                    _showTooltipAndSheet(context, day, minutes),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            label:
                'Colour scale from less to more reading. The darkest square '
                'is $scaleMax minutes or more.',
            excludeSemantics: true,
            child: Row(
              children: [
                Text(
                  'Less',
                  style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
                ),
                const SizedBox(width: AppSpacing.xs),
                for (var level = 0; level < 5; level++) ...[
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      color: _levelColor(c, level),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'More',
                  style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Text(
                '$activeDays active ${activeDays == 1 ? 'day' : 'days'} in $_year',
                style: AppTextStyles.bodySmall.copyWith(color: c.ink),
              ),
              Text(
                'Longest streak: ${streaks.longest} days',
                style: AppTextStyles.bodySmall.copyWith(color: c.ink),
              ),
              Text(
                'Current streak: ${streaks.current} days',
                style: AppTextStyles.bodySmall.copyWith(color: c.ink),
              ),
              if (streaks.bestDay != null)
                Text(
                  'Best day: ${DateFormat.MMMd().format(streaks.bestDay!)} '
                  '(${_duration(streaks.bestMinutes)})',
                  style: AppTextStyles.bodySmall.copyWith(color: c.ink),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'You read on $summary% of days in $_year.',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
          if (widget.sessions.isEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Your first session lights up the first square',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton(
              onPressed: widget.onStart,
              child: const Text('Start a reading session'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickYear(List<int> years) async {
    final year = await showShelfActions<int>(
      context,
      title: 'Reading activity year',
      actions: [for (final year in years) ShelfAction(year, '$year')],
    );
    if (year == null || !mounted) return;
    Haptics.selection();
    setState(() => _year = year);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Color _levelColor(ShelfColors c, int level) => c.heatScale[level];

  String _duration(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
  }

  void _showTooltipAndSheet(BuildContext context, DateTime day, int minutes) {
    Haptics.selection();
    unawaited(
      showModalBottomSheet<void>(
        useRootNavigator: true,
        context: context,
        builder: (_) {
          final c = context.c;
          final matching = widget.sessions.where((session) {
            final start = session.startedAt.toLocal();
            final end = session.endedAt.toLocal();
            final nextDay = DateTime(day.year, day.month, day.day + 1);
            return start.isBefore(nextDay) && end.isAfter(day);
          }).toList();
          final pages = matching.fold(
            0,
            (sum, session) => sum + session.pagesRead,
          );
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${DateFormat.E().format(day)}, ${DateFormat.MMMd().format(day)} '
                      '· $minutes min · $pages pages',
                      style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (matching.isNotEmpty)
                      Text(
                        'View sessions',
                        style: AppTextStyles.labelMedium.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    if (matching.isEmpty)
                      Text(
                        'No sessions',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: c.inkSecondary,
                        ),
                      )
                    else
                      for (final session in matching)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Text(
                            '${_bookTitle(session.bookId)} · '
                            '${_timeForDay(session, day)} · '
                            '${_minutesForDay(session, day)} min · '
                            '${session.pagesRead} pages',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: c.ink,
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _bookTitle(String id) {
    for (final book in widget.library) {
      if (book.id == id) return book.title;
    }
    return 'Book';
  }

  String _timeForDay(ReadingSession session, DateTime day) {
    final start = session.startedAt.toLocal();
    final end = session.endedAt.toLocal();
    final nextDay = DateTime(day.year, day.month, day.day + 1);
    final segmentStart = start.isAfter(day) ? start : day;
    final segmentEnd = end.isBefore(nextDay) ? end : nextDay;
    return '${DateFormat.jm().format(segmentStart)}-'
        '${DateFormat.jm().format(segmentEnd)}';
  }

  int _minutesForDay(ReadingSession session, DateTime day) {
    final start = session.startedAt.toLocal();
    final end = session.endedAt.toLocal();
    final nextDay = DateTime(day.year, day.month, day.day + 1);
    final segmentStart = start.isAfter(day) ? start : day;
    final segmentEnd = end.isBefore(nextDay) ? end : nextDay;
    return segmentEnd.difference(segmentStart).inMinutes;
  }
}

class _ReadingHeatmapPainter extends CustomPainter {
  const _ReadingHeatmapPainter({
    required this.matrix,
    required this.buckets,
    required this.today,
    required this.scaleMax,
    required this.colors,
    required this.onDaySelected,
  });

  final List<List<DateTime?>> matrix;
  final Map<String, int> buckets;
  final DateTime today;
  final int scaleMax;
  final ShelfColors colors;
  final void Function(DateTime day, int minutes) onDaySelected;

  static const _cellSize = 14.0;
  static const _cellPitch = 17.0;

  @override
  void paint(Canvas canvas, Size size) {
    for (var week = 0; week < matrix.length; week++) {
      for (var row = 0; row < 7; row++) {
        final day = matrix[week][row];
        final rect = Rect.fromLTWH(
          week * _cellPitch,
          row * _cellPitch,
          _cellSize,
          _cellSize,
        );
        final color = day == null
            ? colors.heatEmpty.withValues(alpha: 0.2)
            : day.isAfter(today)
            ? colors.heatEmpty.withValues(alpha: 0.35)
            : colors.heatScale[relativeHeatLevel(
                buckets[heatmapDayKey(day)] ?? 0,
                scaleMax,
              )];
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          Paint()..color = color,
        );
        if (day != null && _sameDay(day, today)) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(4)),
            Paint()
              ..color = colors.primary
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
        }
      }
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (var week = 0; week < matrix.length; week++)
          for (var row = 0; row < 7; row++)
            if (matrix[week][row] case final DateTime day
                when !day.isAfter(today))
              CustomPainterSemantics(
                rect: Rect.fromLTWH(
                  week * _cellPitch,
                  row * _cellPitch,
                  _cellSize,
                  _cellSize,
                ),
                properties: SemanticsProperties(
                  label:
                      '${DateFormat.yMMMd().format(day)}, '
                      '${buckets[heatmapDayKey(day)] ?? 0} minutes read',
                  textDirection: ui.TextDirection.ltr,
                  button: true,
                  onTap: () =>
                      onDaySelected(day, buckets[heatmapDayKey(day)] ?? 0),
                ),
              ),
      ];

  @override
  bool shouldRepaint(covariant _ReadingHeatmapPainter oldDelegate) =>
      oldDelegate.matrix != matrix ||
      oldDelegate.buckets != buckets ||
      oldDelegate.today != today ||
      oldDelegate.scaleMax != scaleMax ||
      oldDelegate.colors != colors;

  @override
  bool shouldRebuildSemantics(covariant _ReadingHeatmapPainter oldDelegate) =>
      shouldRepaint(oldDelegate);

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

/// Which week columns of a heatmap carry a month label, and for which month.
///
/// A month is labelled once, above the column holding its 1st. (Labelling
/// every column that held days 1–7 drew most months twice, because the first
/// seven days usually straddle two weeks.) A partial month at the very start
/// is labelled too, unless another month begins within two columns and the
/// labels would collide.
@visibleForTesting
List<(int, DateTime)> monthLabelColumns(
  List<List<DateTime?>> matrix, {
  bool Function(DateTime day)? include,
}) {
  bool keep(DateTime day) => include == null || include(day);
  final labels = <(int, DateTime)>[];
  for (var week = 0; week < matrix.length; week++) {
    for (final day in matrix[week]) {
      if (day != null && day.day == 1 && keep(day)) {
        labels.add((week, day));
        break;
      }
    }
  }
  if (matrix.isNotEmpty) {
    final first = matrix.first.whereType<DateTime>().where(keep).firstOrNull;
    final startsWithFirst = labels.isNotEmpty && labels.first.$1 == 0;
    final collides = labels.isNotEmpty && labels.first.$1 <= 2;
    if (first != null && !startsWithFirst && !collides) {
      labels.insert(0, (0, first));
    }
  }
  return labels;
}
