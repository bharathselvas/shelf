import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_text_styles.dart';
import '../../../../../core/theme/shelf_colors.dart';
import '../../../../../domain/models/reading_session.dart';
import '../../../../../domain/models/shelf_book.dart';
import '../../../../../domain/services/reading_heatmap.dart';

class ReadingHeatmap extends StatefulWidget {
  const ReadingHeatmap({
    super.key,
    required this.sessions,
    required this.library,
    required this.now,
    required this.goalMinutes,
    this.onStart,
  });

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

    final years = List<int>.generate(
      widget.now.year - 2020 + 1,
      (index) => widget.now.year - index,
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reading activity',
            style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final year in years)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text('$year'),
                      selected: year == _year,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _year = year);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_scroll.hasClients) {
                            _scroll.jumpTo(_scroll.position.maxScrollExtent);
                          }
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 142,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              reverse: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: matrix.length * 17,
                        height: 20,
                        child: Stack(
                          children: [
                            for (var week = 0; week < matrix.length; week++)
                              for (final day in matrix[week])
                                if (day != null &&
                                    day.day <= 7 &&
                                    (isCurrentYear || day.year == _year))
                                  Positioned(
                                    left: week * 17,
                                    top: 0,
                                    child: Text(
                                      DateFormat.MMMM()
                                          .format(day)
                                          .substring(0, 3),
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
                          final week = (details.localPosition.dx / 17).floor();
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
                        child: CustomPaint(
                          key: const ValueKey('reading-heatmap-canvas'),
                          size: Size(matrix.length * 17, 119),
                          painter: _ReadingHeatmapPainter(
                            matrix: matrix,
                            buckets: buckets,
                            today: today,
                            goalMinutes: widget.goalMinutes,
                            colors: c,
                            onDaySelected: (day, minutes) =>
                                _showTooltipAndSheet(context, day, minutes),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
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
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Text(
                '$activeDays active ${activeDays == 1 ? 'day' : 'days'} this year',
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

  Color _levelColor(ShelfColors c, int level) {
    if (level == 0) return c.track;
    return c.primary.withValues(
      alpha: switch (level) {
        1 => 0.28,
        2 => 0.45,
        3 => 0.68,
        _ => 1,
      },
    );
  }

  String _duration(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
  }

  void _showTooltipAndSheet(BuildContext context, DateTime day, int minutes) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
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
    required this.goalMinutes,
    required this.colors,
    required this.onDaySelected,
  });

  final List<List<DateTime?>> matrix;
  final Map<String, int> buckets;
  final DateTime today;
  final int goalMinutes;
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
            ? colors.track.withValues(alpha: 0.2)
            : day.isAfter(today)
            ? colors.track.withValues(alpha: 0.08)
            : _intensityColor(
                getIntensityLevel(
                  buckets[heatmapDayKey(day)] ?? 0,
                  goalMinutes: goalMinutes,
                ),
              );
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
      oldDelegate.goalMinutes != goalMinutes ||
      oldDelegate.colors != colors;

  @override
  bool shouldRebuildSemantics(covariant _ReadingHeatmapPainter oldDelegate) =>
      shouldRepaint(oldDelegate);

  Color _intensityColor(int level) {
    if (level == 0) return colors.track;
    return colors.primary.withValues(
      alpha: switch (level) {
        1 => 0.28,
        2 => 0.45,
        3 => 0.68,
        _ => 1,
      },
    );
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}
