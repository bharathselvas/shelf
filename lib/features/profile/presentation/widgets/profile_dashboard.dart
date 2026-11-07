import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/models/reading_insights.dart';
import '../../../../domain/models/reading_streak.dart';
import '../../../../domain/services/reading_analytics_builder.dart';
import '../../../shared/presentation/widgets/load_failure.dart';

/// A reader dashboard built entirely from real data.
///
/// Everything on this screen is derived: finished books from the shelf, pages
/// and time from recorded sessions, streaks from reading days, insights from
/// those same numbers. There are no counters to increment and no sample
/// figures, so an empty library shows zeros rather than flattering placeholders.
class ProfileDashboard extends StatelessWidget {
  const ProfileDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'READING STATS',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        const _AllTimeStats(),
        const SizedBox(height: AppSpacing.lg),
        const _StreakCard(),
        const SizedBox(height: AppSpacing.lg),
        const _ActivityCard(),
        const SizedBox(height: AppSpacing.xl),
        const _InsightsCard(),
      ],
    );
  }
}

/// Library composition: what the reader has, by status.
class _ShelfBreakdown extends StatelessWidget {
  const _ShelfBreakdown();

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final library = shelf.allBooks;
    if (library.isEmpty) return const SizedBox.shrink();

    final finished = shelf.finishedBooks.length;
    final reading = shelf.readingBooks.length;
    final want = shelf.wantToReadBooks.length;
    final total = library.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR SHELF',
          style: AppTextStyles.sectionHeader.copyWith(
            color: context.c.inkSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _Bar(
          label: 'Finished',
          count: finished,
          total: total,
          color: context.c.finishedTag,
        ),
        _Bar(
          label: 'Reading',
          count: reading,
          total: total,
          color: context.c.readingTag,
        ),
        _Bar(
          label: 'Want to read',
          count: want,
          total: total,
          color: context.c.wantTag,
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  final String label;
  final int count;
  final int total;
  final Color color;

  const _Bar({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Flexible on both sides, so a long label wraps instead of
              // pushing the count off the edge.
              Flexible(
                child: Text(
                  label,
                  style: AppTextStyles.bodySmall.copyWith(color: c.ink),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  '$count',
                  textAlign: TextAlign.right,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : count / total,
              minHeight: 6,
              backgroundColor: c.track,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }
}

/// All-time totals over every recorded session.
class _AllTimeStats extends StatefulWidget {
  const _AllTimeStats();

  @override
  State<_AllTimeStats> createState() => _AllTimeStatsState();
}

class _AllTimeStatsState extends State<_AllTimeStats> {
  int _revision = 0;
  int _seen = -1;
  late Future<ReadingAnalytics> _analytics;

  @override
  void initState() {
    super.initState();
    _analytics = ShelfScope.read(context).analytics(AnalyticsPeriod.allTime);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    if (_seen != shelf.revision) {
      _seen = shelf.revision;
      _revision++;
      _analytics = shelf.analytics(AnalyticsPeriod.allTime);
    }

    return FutureBuilder<ReadingAnalytics>(
      key: ValueKey(_revision),
      future: _analytics,
      builder: (context, snapshot) {
        final analytics = snapshot.data;
        if (analytics == null) {
          // Loading, or failed. A permanent spinner for a failed read tells the
          // reader the app is still working when it has given up.
          if (snapshot.hasError) {
            return const InlineLoadFailure(
              message: 'Your reading totals could not be read.',
            );
          }
          return const SizedBox(
            height: 60,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final stats = analytics.summary;
        final finished = shelf.finishedBooks.length;
        final tiles = <(String, String)>[
          ('BOOKS FINISHED', '$finished'),
          ('PAGES READ', '${stats.pagesRead}'),
          ('READING TIME', _duration(stats.readingDuration.inMinutes)),
          ('SESSIONS', '${stats.sessionCount}'),
        ];

        return Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = (constraints.maxWidth - AppSpacing.lg) / 2;
                return Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.lg,
                  children: [
                    for (final item in tiles)
                      SizedBox(
                        width: itemWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.$2,
                              style: AppTextStyles.headlineMedium.copyWith(
                                color: c.ink,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              item.$1,
                              style: AppTextStyles.labelSmall.copyWith(
                                color: c.inkTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            const _ShelfBreakdown(),
          ],
        );
      },
    );
  }
}

/// Current and longest streak, from real reading days.
class _StreakCard extends StatefulWidget {
  const _StreakCard();

  @override
  State<_StreakCard> createState() => _StreakCardState();
}

class _StreakCardState extends State<_StreakCard> {
  int _revision = 0;
  int _seen = -1;
  late Future<ReadingStreak> _streak;

  @override
  void initState() {
    super.initState();
    _streak = ShelfScope.read(context).streak();
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    if (_seen != shelf.revision) {
      _seen = shelf.revision;
      _revision++;
      _streak = shelf.streak();
    }

    return FutureBuilder<ReadingStreak>(
      key: ValueKey(_revision),
      future: _streak,
      builder: (context, snapshot) {
        final c = context.c;
        final streak = snapshot.data;
        return Container(
          padding: const EdgeInsets.all(AppSpacing.cardPadding),
          decoration: BoxDecoration(
            color: c.card,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadii.lg),
          ),
          child: streak == null
              // Never `ReadingStreak.empty` here. That would render "0 days /
              // 0 days" in the dashboard's largest type — the most confident
              // claim on the screen — for a database that was never read.
              ? const InlineLoadFailure(
                  message: 'Your streaks could not be read.',
                )
              : Row(
                  children: [
                    Expanded(
                      child: _StreakStat(
                        label: 'CURRENT STREAK',
                        value: '${streak.current}',
                        unit: streak.current == 1 ? 'day' : 'days',
                        highlight: streak.hasStreak,
                      ),
                    ),
                    Container(width: 1, height: 40, color: c.divider),
                    Expanded(
                      child: _StreakStat(
                        label: 'LONGEST STREAK',
                        value: '${streak.longest}',
                        unit: streak.longest == 1 ? 'day' : 'days',
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _StreakStat extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final bool highlight;

  const _StreakStat({
    required this.label,
    required this.value,
    required this.unit,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      children: [
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(
            color: c.inkTertiary,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            if (highlight) ...[
              Icon(Icons.local_fire_department, size: 18, color: c.success),
              const SizedBox(width: 4),
            ],
            // Flexible: the figure and its unit sit side by side in a fixed
            // tile, and at a large text scale the two no longer fitted.
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.displayMedium.copyWith(
                  color: highlight ? c.success : c.ink,
                ),
              ),
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                unit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Pace figures: how long a typical session is, and how it compares.
class _ActivityCard extends StatefulWidget {
  const _ActivityCard();

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard> {
  int _revision = 0;
  int _seen = -1;
  late Future<_Pace> _pace;

  @override
  void initState() {
    super.initState();
    _pace = _load();
  }

  Future<_Pace> _load() async {
    final shelf = ShelfScope.read(context);
    final analytics = await shelf.analytics(AnalyticsPeriod.allTime);
    final summary = analytics.summary;
    return _Pace(
      sessionCount: summary.sessionCount,
      activeDays: summary.activeDays,
      avgMinutes: summary.averageSessionDuration.inMinutes,
      avgPages: summary.averagePagesPerSession,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    if (_seen != shelf.revision) {
      _seen = shelf.revision;
      _revision++;
      _pace = _load();
    }

    return FutureBuilder<_Pace>(
      key: ValueKey(_revision),
      future: _pace,
      builder: (context, snapshot) {
        final pace = snapshot.data;
        if (snapshot.hasError) {
          return const InlineLoadFailure(
            message: 'Your reading pace could not be read.',
          );
        }
        if (pace == null) return const SizedBox.shrink();
        if (pace.sessionCount == 0) {
          return Text(
            'No reading sessions recorded yet.',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
          );
        }
        final rows = <(String, String)>[
          ('Average session', '${pace.avgMinutes} min'),
          ('Average pages per session', '${pace.avgPages.round()}'),
          ('Active days', '${pace.activeDays}'),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Flexible on both sides: "Average pages per session" and
                    // its value could not both fit at a large text scale.
                    Flexible(
                      child: Text(
                        row.$1,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        row.$2,
                        textAlign: TextAlign.right,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Pace {
  final int sessionCount;
  final int activeDays;
  final int avgMinutes;
  final double avgPages;

  const _Pace({
    required this.sessionCount,
    required this.activeDays,
    required this.avgMinutes,
    required this.avgPages,
  });
}

/// Deterministic, derived insights.
class _InsightsCard extends StatefulWidget {
  const _InsightsCard();

  @override
  State<_InsightsCard> createState() => _InsightsCardState();
}

class _InsightsCardState extends State<_InsightsCard> {
  int _revision = 0;
  int _seen = -1;
  late Future<List<ReadingInsight>> _insights;

  @override
  void initState() {
    super.initState();
    _insights = ShelfScope.read(context).insights();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    if (_seen != shelf.revision) {
      _seen = shelf.revision;
      _revision++;
      _insights = shelf.insights();
    }

    return FutureBuilder<List<ReadingInsight>>(
      key: ValueKey(_revision),
      future: _insights,
      builder: (context, snapshot) {
        final insights = snapshot.data;
        if (snapshot.hasError) {
          return const InlineLoadFailure(
            message: 'Your insights could not be calculated.',
          );
        }
        if (insights == null) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'INSIGHTS',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (insights.isEmpty)
              Text(
                'Insights appear once there is enough reading behind them — a '
                'handful of sessions is not a pattern.',
                style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
              )
            else
              for (final insight in insights)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: _InsightTile(insight: insight),
                ),
          ],
        );
      },
    );
  }
}

class _InsightTile extends StatelessWidget {
  final ReadingInsight insight;

  const _InsightTile({required this.insight});

  static const _icons = {
    InsightKind.volume: Icons.auto_stories_outlined,
    InsightKind.consistency: Icons.local_fire_department_outlined,
    InsightKind.pace: Icons.speed_outlined,
    InsightKind.preference: Icons.favorite_outline,
    InsightKind.record: Icons.emoji_events_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _icons[insight.kind] ?? Icons.insights_outlined,
            size: 16,
            color: c.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        insight.title,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      insight.value,
                      style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                    ),
                  ],
                ),
                if (insight.detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    insight.detail!,
                    style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `45 min`, `2h 10m`, or `2h`.
String _duration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}
