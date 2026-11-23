import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../app/state/book_content.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/models/reading_insights.dart';
import '../../../../domain/models/reading_streak.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/activity_intensity.dart';
import '../../../../domain/services/book_source_selector.dart';
import '../../../../domain/services/reading_heatmap.dart';
import '../../../../domain/services/reading_analytics_builder.dart';
import '../../../session/presentation/screens/reading_session_screen.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../shelf/presentation/screens/shelf_screen.dart';
import 'reading_heatmap.dart';

class ProfileDashboard extends StatefulWidget {
  const ProfileDashboard({super.key, this.onOpenShelf, this.onSourceSelected});

  final VoidCallback? onOpenShelf;
  final ValueChanged<String>? onSourceSelected;

  @override
  State<ProfileDashboard> createState() => _ProfileDashboardState();
}

class _ProfileDashboardState extends State<ProfileDashboard> {
  late Future<_ProfileData> _data;
  int _seenRevision = -1;

  @override
  void initState() {
    super.initState();
    final shelf = ShelfScope.read(context);
    _seenRevision = shelf.revision;
    _data = _load(shelf);
  }

  Future<_ProfileData> _load(ShelfState shelf) async {
    final library = shelf.allBooks;
    final analytics = await shelf.analytics(AnalyticsPeriod.allTime);
    final minutesByDay = bucketMinutesByDay(analytics.sessions);
    final streak = ReadingStreakCalculator.calculate(
      minutesByDay.entries
          .where((entry) => entry.value > 0)
          .map((entry) => DateTime.parse(entry.key)),
      nowLocal: shelf.nowLocal,
    );
    final insights = analytics.sessions.length < 3 || library.isEmpty
        ? const <ReadingInsight>[]
        : ReadingInsightBuilder.build(
            analytics: analytics,
            streak: streak,
            library: library,
            booksById: booksByIdOf(library),
            nowLocal: shelf.nowLocal,
          );
    return _ProfileData(
      analytics: analytics,
      streak: streak,
      insights: insights,
    );
  }

  void _reload(ShelfState shelf) {
    setState(() {
      _seenRevision = shelf.revision;
      _data = _load(shelf);
    });
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    if (_seenRevision != shelf.revision) {
      _seenRevision = shelf.revision;
      _data = _load(shelf);
    }

    return FutureBuilder<_ProfileData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LoadFailure(
            message: 'Your reading activity could not be loaded.',
            onRetry: () => _reload(shelf),
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final now = shelf.nowLocal;
        final today = DateTime(now.year, now.month, now.day);
        final minutesToday =
            bucketMinutesByDay(data.analytics.sessions)[heatmapDayKey(today)] ??
            0;
        final library = shelf.allBooks;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TodayGoalCard(
              streak: data.streak,
              minutesToday: minutesToday,
              goalMinutes: 20,
              onOpenShelf: widget.onOpenShelf,
            ),
            const SizedBox(height: AppSpacing.xxl),
            ReadingHeatmap(
              sessions: data.analytics.sessions,
              library: library,
              now: now,
              goalMinutes: 20,
              onStart: () => _startReading(shelf),
            ),
            const SizedBox(height: AppSpacing.xxl),
            SourcesSummary(
              books: library,
              nowLocal: now,
              readingDuration: data.analytics.summary.readingDuration,
              onSourceSelected: (source) => _openSource(context, source),
            ),
            const SizedBox(height: AppSpacing.xxl),
            if (data.insights.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xxl),
              _Insights(insights: data.insights),
            ],
            const SizedBox(height: AppSpacing.xxxl),
          ],
        );
      },
    );
  }

  void _openSource(BuildContext context, String source) {
    HapticFeedback.selectionClick();
    final callback = widget.onSourceSelected;
    if (callback != null) {
      callback(source);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShelfScreen(sourceFilter: source),
      ),
    );
  }

  Future<void> _startReading(ShelfState shelf) async {
    final active = shelf.activeSession;
    final book = active == null
        ? (shelf.readingBooks.isNotEmpty
              ? shelf.readingBooks.first
              : shelf.wantToReadBooks.isNotEmpty
              ? shelf.wantToReadBooks.first
              : null)
        : shelf.bookById(active.bookId);
    if (book == null || !shelf.sessionsSupported) {
      final callback = widget.onOpenShelf;
      if (callback != null) {
        callback();
      } else {
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const ShelfScreen()));
      }
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    if (active == null) {
      final started = await shelf.startReadingSession(book.id);
      if (!mounted) return;
      if (!started) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              shelf.lastFailureMessage ?? 'Could not start the session.',
            ),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReadingSessionScreen(bookId: book.id),
      ),
    );
  }
}

class _ProfileData {
  const _ProfileData({
    required this.analytics,
    required this.streak,
    required this.insights,
  });

  final ReadingAnalytics analytics;
  final ReadingStreak streak;
  final List<ReadingInsight> insights;
}

class _TodayGoalCard extends StatefulWidget {
  const _TodayGoalCard({
    required this.streak,
    required this.minutesToday,
    required this.goalMinutes,
    this.onOpenShelf,
  });

  final ReadingStreak streak;
  final int minutesToday;
  final int goalMinutes;
  final VoidCallback? onOpenShelf;

  @override
  State<_TodayGoalCard> createState() => _TodayGoalCardState();
}

class _TodayGoalCardState extends State<_TodayGoalCard> {
  bool _starting = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final goalMinutes = widget.goalMinutes;
    final progress = (widget.minutesToday / goalMinutes).clamp(0.0, 1.0);
    final subtitle = widget.streak.current == 0
        ? 'Your first session starts your streak.'
        : widget.minutesToday == 0
        ? 'A little reading today keeps your streak going.'
        : 'You are building a reading rhythm.';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                color: widget.streak.current > 0 ? c.success : c.inkTertiary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  widget.streak.current > 0
                      ? '${widget.streak.current}-day streak'
                      : 'Start a reading streak',
                  style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                  maxLines: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final content = Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 76,
                    height: 76,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: progress),
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, child) =>
                              CircularProgressIndicator(
                                value: value,
                                strokeWidth: 7,
                                backgroundColor: c.track,
                                color: c.primary,
                              ),
                        ),
                        Text(
                          '${widget.minutesToday}',
                          style: AppTextStyles.titleLarge.copyWith(
                            color: c.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "TODAY'S $goalMinutes-MIN GOAL",
                          style: AppTextStyles.labelSmall.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${widget.minutesToday} of $goalMinutes minutes',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: c.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          subtitle,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final button = ElevatedButton.icon(
                onPressed: _starting ? null : _startReading,
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(_starting ? 'Starting…' : 'Read 10 min today'),
              );

              if (constraints.maxWidth < 430 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.4) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    content,
                    const SizedBox(height: AppSpacing.lg),
                    button,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: content),
                  const SizedBox(width: AppSpacing.md),
                  button,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _startReading() async {
    if (_starting) return;
    final shelf = ShelfScope.read(context);
    final active = shelf.activeSession;
    final book = active == null
        ? shelf.currentlyReading ??
              (shelf.wantToReadBooks.isEmpty
                  ? null
                  : shelf.wantToReadBooks.first)
        : shelf.bookById(active.bookId);

    if (book == null || !shelf.sessionsSupported) {
      widget.onOpenShelf?.call();
      if (widget.onOpenShelf == null && mounted) {
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const ShelfScreen()));
      }
      return;
    }

    setState(() => _starting = true);
    await HapticFeedback.mediumImpact();
    if (active == null) {
      final started = await shelf.startReadingSession(book.id);
      if (!mounted) return;
      if (!started) {
        setState(() => _starting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              shelf.lastFailureMessage ?? 'Could not start the session.',
            ),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReadingSessionScreen(bookId: book.id),
      ),
    );
    if (mounted) setState(() => _starting = false);
  }
}

/// Acquisition totals and the source-to-library filter entry point.
class SourcesSummary extends StatefulWidget {
  const SourcesSummary({
    super.key,
    required this.books,
    required this.nowLocal,
    required this.readingDuration,
    required this.onSourceSelected,
  });

  final List<ShelfBook> books;
  final DateTime nowLocal;
  final Duration readingDuration;
  final ValueChanged<String> onSourceSelected;

  @override
  State<SourcesSummary> createState() => _SourcesSummaryState();
}

class _SourcesSummaryState extends State<SourcesSummary> {
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final summary = BookSourceSelector.summarize(
      books: widget.books,
      period: BookSpendingPeriod.year,
      nowLocal: widget.nowLocal,
    );
    final hasPrices = summary.totalSpentByCurrency.isNotEmpty;
    final hours = widget.readingDuration.inMinutes / 60;
    final canShowHourlyInsight = hours >= 1 && hasPrices;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Book sources',
            style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'TOTAL SPENT',
            style: AppTextStyles.labelSmall.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (hasPrices)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                _formatAmounts(summary.totalSpentByCurrency),
                key: ValueKey(summary.totalSpentByCurrency),
                style: AppTextStyles.displayMedium.copyWith(color: c.ink),
              ),
            )
          else
            Text(
              'Add where you got your books to see what your library costs.',
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
          if (hasPrices) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${summary.totalPaidBooks} paid '
              '${summary.totalPaidBooks == 1 ? 'book' : 'books'}'
              '${_averageLabel(summary)}',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ],
          if (canShowHourlyInsight) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Cost per hour read · '
              '${_formatAmounts({for (final entry in summary.totalSpentByCurrency.entries) entry.key: entry.value / hours})}',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ],
          if (summary.sourceCounts.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            for (final source in summary.sources)
              _SourceRow(
                source: source,
                count: summary.sourceCounts[source] ?? 0,
                spent: summary.totalSpentBySource[source] ?? const {},
                period: BookSpendingPeriod.year,
                onTap: () => widget.onSourceSelected(source),
              ),
          ],
        ],
      ),
    );
  }

  String _averageLabel(BookSourceSummary summary) {
    if (summary.totalSpentByCurrency.isEmpty) return '';
    final averages = <String>[];
    for (final entry in summary.totalSpentByCurrency.entries) {
      final count = summary.paidBooksByCurrency[entry.key] ?? 0;
      if (count == 0) continue;
      averages.add(
        '${_formatCurrency(entry.key, entry.value / count)}'
        ' per book',
      );
    }
    if (averages.isEmpty) return '';
    return ' · avg ${averages.join(' / ')}';
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.source,
    required this.count,
    required this.spent,
    required this.period,
    required this.onTap,
  });

  final String source;
  final int count;
  final Map<String, double> spent;
  final BookSpendingPeriod period;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final periodLabel = 'lifetime';
    return Semantics(
      button: true,
      label:
          'Filter library to $source, $count '
          '${count == 1 ? 'book' : 'books'}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    source,
                    style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                  ),
                ),
                Text(
                  '$count ${count == 1 ? 'book' : 'books'}',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                if (spent.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      '${_formatAmounts(spent)} $periodLabel',
                      textAlign: TextAlign.end,
                      style: AppTextStyles.bodySmall.copyWith(color: c.ink),
                    ),
                  ),
                ],
                const SizedBox(width: AppSpacing.xs),
                Icon(Icons.chevron_right, size: 20, color: c.inkTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Retained in source only for lightweight old-widget test compatibility.
// ignore: unused_element
class _WeeklyActivityChart extends StatelessWidget {
  const _WeeklyActivityChart({
    required this.activity,
    required this.nowLocal,
    required this.hasHistory,
  });

  final List<DailyReadingActivity> activity;
  final DateTime nowLocal;
  final bool hasHistory;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final byDay = {for (final day in activity) day.key: day};
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final days = [
      for (var index = 6; index >= 0; index--)
        today.subtract(Duration(days: index)),
    ];
    final minutes = [
      for (final date in days)
        byDay[localDayKey(date)]?.readingDuration.inMinutes ?? 0,
    ];
    final peak = minutes.fold<int>(
      0,
      (maximum, value) => value > maximum ? value : maximum,
    );
    final names = DateFormat.E();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reading this week',
            style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
          ),
          if (!hasHistory) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Your first session starts your streak.',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 128,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var index = 0; index < days.length; index++)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${names.format(days[index])}: ${minutes[index]} '
                          '${minutes[index] == 1 ? 'minute' : 'minutes'}',
                      child: Semantics(
                        label:
                            '${DateFormat.yMMMMd().format(days[index])}: '
                            '${minutes[index]} minutes read',
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            SizedBox(
                              height: 82,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    end: peak == 0
                                        ? 0
                                        : (minutes[index] / peak).clamp(
                                            0.0,
                                            1.0,
                                          ),
                                  ),
                                  duration: const Duration(milliseconds: 400),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, value, _) => Container(
                                    width: 18,
                                    height: peak == 0
                                        ? 3
                                        : math.max(3.0, value * 78),
                                    decoration: BoxDecoration(
                                      color: minutes[index] == 0
                                          ? c.track
                                          : c.primary,
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.xs,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              names.format(days[index]).substring(0, 1),
                              style: AppTextStyles.caption.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Retained in source only for lightweight old-widget test compatibility.
// ignore: unused_element
class _YearActivityHeatmap extends StatelessWidget {
  const _YearActivityHeatmap({required this.activity, required this.nowLocal});

  final List<DailyReadingActivity> activity;
  final DateTime nowLocal;

  static const _weeks = 52;
  static const _cell = 10.0;
  static const _gap = 3.0;
  static const _monthLabelWidth = 36.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final currentMonday = today.subtract(Duration(days: today.weekday - 1));
    final firstMonday = currentMonday.subtract(
      const Duration(days: 7 * (_weeks - 1)),
    );
    final gridWidth = _weeks * (_cell + _gap) - _gap;
    final monthLabels = <({double left, String label})>[];
    for (var week = 0; week < _weeks; week++) {
      final weekStart = firstMonday.add(Duration(days: week * 7));
      final previousWeek = firstMonday.add(Duration(days: (week - 1) * 7));
      final label = _monthLabel(weekStart, previousWeek, week);
      if (label.isNotEmpty) {
        final marker = (
          left: math
              .min(week * (_cell + _gap), gridWidth - _monthLabelWidth)
              .toDouble(),
          label: label,
        );
        if (monthLabels.isNotEmpty &&
            marker.left - monthLabels.last.left < _monthLabelWidth) {
          monthLabels[monthLabels.length - 1] = marker;
        } else {
          monthLabels.add(marker);
        }
      }
    }
    final byDay = {for (final day in activity) day.key: day};

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your reading year',
            style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'A year of small moments, one day at a time.',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: gridWidth,
                  height: AppSpacing.lg,
                  child: Stack(
                    children: [
                      for (final marker in monthLabels)
                        Positioned(
                          left: marker.left,
                          child: SizedBox(
                            width: _monthLabelWidth,
                            child: Text(
                              marker.label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption.copyWith(
                                color: c.inkTertiary,
                                fontSize: 9,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var week = 0; week < _weeks; week++) ...[
                      if (week > 0) const SizedBox(width: _gap),
                      Column(
                        children: [
                          for (var weekday = 0; weekday < 7; weekday++) ...[
                            if (weekday > 0) const SizedBox(height: _gap),
                            _HeatCell(
                              date: firstMonday.add(
                                Duration(days: week * 7 + weekday),
                              ),
                              today: today,
                              activity: byDay,
                              size: _cell,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Less  □ □ □ □  More',
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          ),
        ],
      ),
    );
  }

  String _monthLabel(DateTime week, DateTime previousWeek, int index) {
    if (index == 0 || week.month != previousWeek.month) {
      return DateFormat.MMM().format(week);
    }
    return '';
  }
}

class _HeatCell extends StatelessWidget {
  const _HeatCell({
    required this.date,
    required this.today,
    required this.activity,
    required this.size,
  });

  final DateTime date;
  final DateTime today;
  final Map<String, DailyReadingActivity> activity;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final day = activity[localDayKey(date)];
    final future = date.isAfter(today);
    final level = day == null || day.isEmpty
        ? 0
        : ActivityIntensity.level(day.readingDuration);
    final dateLabel = DateFormat.yMMMMd().format(date);
    final detail = day == null || day.isEmpty
        ? 'no reading'
        : '${day.readingDuration.inMinutes} minutes';

    return Tooltip(
      message: '$dateLabel: $detail',
      child: Semantics(
        label: '$dateLabel: $detail',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: future ? null : c.heatScale[level],
            border: date == today
                ? Border.all(color: c.primary, width: 1.5)
                : null,
            borderRadius: BorderRadius.circular(AppRadii.xs),
          ),
        ),
      ),
    );
  }
}

class _Insights extends StatelessWidget {
  const _Insights({required this.insights});

  final List<ReadingInsight> insights;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'A few patterns',
          style: AppTextStyles.editorialHeading.copyWith(color: c.ink),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final insight in insights)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(AppRadii.lg),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_insightIcon(insight.kind), color: c.primary, size: 20),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          insight.title,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                        Text(
                          insight.value,
                          style: AppTextStyles.titleMedium.copyWith(
                            color: c.ink,
                          ),
                        ),
                        if (insight.detail != null)
                          Text(
                            insight.detail!,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: c.inkTertiary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  IconData _insightIcon(InsightKind kind) => switch (kind) {
    InsightKind.volume => Icons.auto_stories_outlined,
    InsightKind.consistency => Icons.local_fire_department_outlined,
    InsightKind.pace => Icons.speed_outlined,
    InsightKind.preference => Icons.favorite_outline,
    InsightKind.record => Icons.emoji_events_outlined,
  };
}

String _formatAmounts(Map<String, double> amounts) {
  return amounts.entries
      .where((entry) => entry.value.isFinite)
      .map((entry) => _formatCurrency(entry.key, entry.value))
      .join(' · ');
}

String _formatCurrency(String currency, double amount) {
  try {
    return NumberFormat.simpleCurrency(name: currency).format(amount);
  } on ArgumentError {
    return '$currency ${NumberFormat('#,##0.00').format(amount)}';
  }
}
