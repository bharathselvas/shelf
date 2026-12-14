import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/widgets/shelf_grouped_list.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/analytics_selector.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';

/// What the numbers add up to: when the current book will be done, then a few
/// findings written as sentences with the evidence under each. Every claim
/// needs a minimum sample, so one session never "reveals a habit".
class InsightsSection extends StatelessWidget {
  const InsightsSection({
    super.key,
    required this.snapshot,
    required this.allSessions,
    required this.library,
    required this.now,
  });

  final AnalyticsSnapshot snapshot;
  final List<ReadingSession> allSessions;
  final List<ShelfBook> library;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final forecasts = _forecasts();
    final findings = _findings();
    final c = context.c;
    if (forecasts.isEmpty && findings.isEmpty) {
      return _Panel(
        child: Text(
          'Insights unlock after a few more sessions.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Insights'),
        for (final forecast in forecasts) ...[
          _ForecastCard(forecast),
          const SizedBox(height: AppSpacing.md),
        ],
        if (findings.isNotEmpty)
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < findings.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                      child: Container(
                        height: AppSpacing.hairline,
                        color: c.border,
                      ),
                    ),
                  Text(
                    findings[i].title,
                    style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    findings[i].evidence,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  /// Up to two books being read, forecast from the reader's own pace across all
  /// history and how much they read over the last two weeks.
  List<_Forecast> _forecasts() {
    final pages = allSessions.fold(0, (sum, s) => sum + s.pagesRead);
    final minutes = allSessions.fold(0, (sum, s) => sum + s.duration.inMinutes);
    if (pages < 20 || minutes < 30) return const [];
    final from = now.subtract(const Duration(days: 14));
    final daily =
        allSessions
            .where((s) => s.startedAt.toLocal().isAfter(from))
            .fold(0, (sum, s) => sum + s.duration.inMinutes) /
        14;
    if (daily <= 0) return const [];

    final reading = library.where((b) => b.isReading).toList()
      ..sort((a, b) => b.currentPage.compareTo(a.currentPage));
    return [
      for (final book in reading)
        if ((book.totalPages ?? 0) > book.currentPage)
          _Forecast(
            book: book,
            date: DateTime(
              now.year,
              now.month,
              now.day +
                  ((book.totalPages! - book.currentPage) /
                          (pages / minutes) /
                          daily)
                      .ceil(),
            ),
            dailyMinutes: daily.ceil(),
          ),
    ].take(2).toList();
  }

  List<_Finding> _findings() {
    final sessions = snapshot.sessions;
    final findings = <_Finding>[];
    final enough = sessions.length >= 5 && snapshot.activeDays >= 3;
    if (enough) {
      final weekend = _weekendFinding();
      if (weekend != null) findings.add(weekend);
      final hour = snapshot.mostActiveHour;
      if (hour != null) {
        final label = DateFormat.j().format(DateTime(2026, 1, 1, hour));
        findings.add(
          _Finding(
            '$label is your reading hour',
            'More of your sessions start then than at any other time.',
          ),
        );
      }
    }
    final pace = _paceFinding();
    if (pace != null) findings.add(pace);
    return findings;
  }

  /// Minutes per calendar day, weekend against weekday: there are fewer weekend
  /// days, so totals would mislead.
  _Finding? _weekendFinding() {
    final days = _days(snapshot, now);
    var weekendDays = 0;
    var weekdayDays = 0;
    for (final day in days) {
      day.weekday >= DateTime.saturday ? weekendDays++ : weekdayDays++;
    }
    var weekend = 0;
    var weekday = 0;
    for (final s in snapshot.sessions) {
      s.startedAt.toLocal().weekday >= DateTime.saturday
          ? weekend += s.duration.inMinutes
          : weekday += s.duration.inMinutes;
    }
    if (weekendDays == 0 || weekdayDays == 0) return null;
    final perWeekend = (weekend / weekendDays).round();
    final perWeekday = (weekday / weekdayDays).round();
    // A few minutes either way is noise, not a habit.
    if ((perWeekend - perWeekday).abs() < 5) return null;
    final more = perWeekend > perWeekday;
    return _Finding(
      'You read most on ${more ? 'weekends' : 'weekdays'}',
      '$perWeekend min a day at weekends, $perWeekday min on weekdays.',
    );
  }

  _Finding? _paceFinding() {
    final speed = snapshot.pagesPerHour;
    if (speed <= 0 || snapshot.readingTime.inMinutes < 30) return null;
    final earlierMinutes = snapshot.previousReadingTime.inMinutes;
    final earlier = earlierMinutes < 30
        ? 0
        : (snapshot.previousPagesRead * 60 / earlierMinutes).round();
    final period = switch (snapshot.period) {
      AnalyticsPeriodView.week => 'week',
      AnalyticsPeriodView.month => 'month',
      AnalyticsPeriodView.year => 'year',
      AnalyticsPeriodView.allTime => null,
    };
    if (earlier > 0 && period != null && (speed - earlier).abs() >= 2) {
      return _Finding(
        speed > earlier ? "You're reading faster" : "You're reading slower",
        '$speed pages an hour, against $earlier the $period before.',
      );
    }
    return _Finding(
      'You read $speed pages an hour',
      'Measured over ${snapshot.readingTime.inMinutes} minutes of reading.',
    );
  }
}

/// How often the reader turns up, and their bests for the period.
class HabitsSection extends StatelessWidget {
  const HabitsSection({super.key, required this.snapshot, required this.now});

  final AnalyticsSnapshot snapshot;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // Days still to come are not days missed.
    final total = _days(snapshot, now, fromFirstSession: false).length;
    final read = snapshot.activeDays;
    final share = total == 0 ? 0.0 : (read / total).clamp(0.0, 1.0);

    final byDay = <DateTime, int>{};
    for (final s in snapshot.sessions) {
      final l = s.startedAt.toLocal();
      final day = DateTime(l.year, l.month, l.day);
      byDay[day] = (byDay[day] ?? 0) + s.pagesRead;
    }
    final busiest = byDay.isEmpty
        ? null
        : byDay.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final streak = snapshot.streak.longest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Reading habits'),
        _Panel(
          child: Semantics(
            label:
                'Read on $read of $total days, '
                '${(share * 100).round()} percent',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$read of $total ${total == 1 ? 'day' : 'days'}',
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'with some reading, ${(share * 100).round()}% of the time',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _Bar(share),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ShelfGroupedSection(
          header: 'Personal records',
          margin: EdgeInsets.zero,
          children: [
            if (streak > 0)
              ShelfGroupedRow(
                title: 'Longest streak',
                value: '$streak ${streak == 1 ? 'day' : 'days'}',
              ),
            if (busiest != null && busiest.value > 0)
              ShelfGroupedRow(
                title: 'Busiest day',
                subtitle: '${busiest.value} pages',
                value: DateFormat.MMMd().format(busiest.key),
              ),
            ShelfGroupedRow(
              title: 'Longest session',
              value: '${snapshot.longestSessionMinutes} min',
            ),
            ShelfGroupedRow(
              title: 'Average session',
              value: '${snapshot.averageSessionMinutes} min',
            ),
            if (snapshot.pagesPerHour > 0)
              ShelfGroupedRow(
                title: 'Reading speed',
                value: '${snapshot.pagesPerHour} pages/hour',
              ),
          ],
        ),
      ],
    );
  }
}

/// The calendar days of the period up to today. [fromFirstSession] starts at
/// the first reading instead, for averages that should not count the days
/// before the reader began.
List<DateTime> _days(
  AnalyticsSnapshot snapshot,
  DateTime now, {
  bool fromFirstSession = true,
}) {
  var from = snapshot.range.from;
  if (fromFirstSession && snapshot.sessions.isNotEmpty) {
    final first = snapshot.sessions
        .map((s) => s.startedAt.toLocal())
        .reduce((a, b) => a.isBefore(b) ? a : b);
    from = DateTime(first.year, first.month, first.day);
  }
  final today = DateTime(now.year, now.month, now.day);
  final to = snapshot.range.to.isAfter(today) ? today : snapshot.range.to;
  return [
    for (
      var day = from;
      !day.isAfter(to);
      day = DateTime(day.year, day.month, day.day + 1)
    )
      day,
  ];
}

class _Forecast {
  const _Forecast({
    required this.book,
    required this.date,
    required this.dailyMinutes,
  });

  final ShelfBook book;
  final DateTime date;
  final int dailyMinutes;
}

class _Finding {
  const _Finding(this.title, this.evidence);

  final String title;
  final String evidence;
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard(this.forecast);

  final _Forecast forecast;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = forecast.book;
    final left = book.totalPages! - book.currentPage;
    return _Panel(
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              height: 84,
              child: BookCoverWidget(book: book.book),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Finish around ${DateFormat.MMMd().format(forecast.date)}',
                    style: AppTextStyles.headlineSmall.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    book.title,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _Bar(book.currentPage / book.totalPages!),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '$left pages left, reading about '
                    '${forecast.dailyMinutes} min a day',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.value);

  final double value;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value,
    minHeight: 6,
    borderRadius: BorderRadius.circular(AppRadii.pill),
    backgroundColor: context.c.track,
    color: context.c.primary,
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTextStyles.headlineMedium.copyWith(
          color: context.c.ink,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: context.c.card,
      borderRadius: BorderRadius.circular(AppRadii.xl),
    ),
    child: child,
  );
}
