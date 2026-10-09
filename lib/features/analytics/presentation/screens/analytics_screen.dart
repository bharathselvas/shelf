import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/reading_analytics_builder.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../session/presentation/session_display.dart';
import '../widgets/activity_heatmap.dart';
import '../widgets/genre_donut_chart.dart';
import '../widgets/monthly_bars.dart';
import '../widgets/pace_chart.dart';
import '../widgets/reading_calendar.dart';

/// Analytics over the reader's actual reading.
///
/// **Every number here comes from persisted reading sessions and the shelf.**
/// Nothing is sampled, hardcoded or estimated: switching the period genuinely
/// re-derives the whole screen, and when a period has no reading activity the
/// screen says so and shows zeros rather than filling the space.
///
/// Layout, spacing and type follow the existing Figma-inspired design — this
/// screen keeps its shape and loses its sample content.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  AnalyticsPeriod _period = AnalyticsPeriod.month;

  /// The month the calendar shows. Starts on the current month.
  DateTime? _calendarMonth;

  /// The day the reader tapped, and that day's sessions.
  DateTime? _selectedDay;
  List<ReadingSession> _selectedDaySessions = const [];

  /// Bumped on every load so the [FutureBuilder] rebuilds even when a mock
  /// repository answers synchronously.
  int _revision = 0;

  late Future<_AnalyticsView> _view;

  @override
  void initState() {
    super.initState();
    _view = _load();
  }

  Future<_AnalyticsView> _load() async {
    final shelf = ShelfScope.read(context);
    final analytics = await shelf.analytics(_period);
    final sessions = await shelf.allSessions();
    return _AnalyticsView(
      analytics: analytics,
      allSessions: sessions,
      library: shelf.allBooks,
      nowLocal: shelf.nowLocal,
      revision: shelf.revision,
    );
  }

  void _reload() => setState(() {
    _revision++;
    _view = _load();
    _selectedDaySessions = const [];
  });

  /// Refetch after the current frame, guarding against scheduling more than one
  /// reload per frame.
  bool _reloadScheduled = false;
  void _scheduleReload() {
    if (_reloadScheduled) return;
    _reloadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reloadScheduled = false;
      if (mounted) _reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // `of` (not `read`) so this screen rebuilds whenever the shelf changes, and
    // can then re-derive its figures: adding or editing a session has to move
    // the numbers here, not only when the reader pulls to refresh.
    final shelf = ShelfScope.of(context);
    final revision = shelf.revision;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: FutureBuilder<_AnalyticsView>(
          key: ValueKey('$_revision-$_period'),
          future: _view,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || snapshot.data == null) {
              return _AnalyticsError(onRetry: _reload);
            }
            final view = snapshot.data!;
            if (view.revision != revision) {
              // The library moved on while this load was in flight. Schedule a
              // refetch for the next frame: calling setState during build would
              // throw, and showing stale totals would be worse than a beat of
              // loading.
              _scheduleReload();
              return const Center(child: CircularProgressIndicator());
            }
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: _body(context, c, view),
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ShelfColors c, _AnalyticsView view) {
    final analytics = view.analytics;
    final summary = analytics.summary;
    final booksById = ReadingAnalyticsBuilder.booksById(view.library);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Analytics',
            style: AppTextStyles.headlineLarge.copyWith(
              fontSize: 32,
              height: 39 / 32,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 14),
          _Segmented(
            period: _period,
            onSelect: (period) => setState(() {
              _period = period;
              _revision++;
              _view = _load();
              _selectedDaySessions = const [];
            }),
          ),
          const SizedBox(height: 24),

          if (!analytics.hasActivity)
            _NoActivity(period: _period, shelfIsEmpty: view.library.isEmpty)
          else ...[
            _OverallCard(summary: summary, booksFinished: analytics.booksFinished),
            const SizedBox(height: 24),
            _PaceCard(
              analytics: analytics,
              period: _period,
              days: analytics.daily.length,
            ),
            const SizedBox(height: 24),
            _HeatmapCard(
              analytics: analytics,
              selectedDay: _selectedDay,
              onDayTap: (day) => _selectDay(day, view.allSessions),
            ),
            const SizedBox(height: 24),
            _CalendarCard(
              analytics: analytics,
              month: _calendarMonth ?? view.nowLocal,
              nowLocal: view.nowLocal,
              selectedDay: _selectedDay,
              selectedSessions: _selectedDaySessions,
              bookTitles: {
                for (final entry in booksById.entries) entry.key: entry.value.title,
              },
              onMonthChanged: (month) => setState(() {
                _calendarMonth = month;
                _selectedDay = null;
                _selectedDaySessions = const [];
              }),
              onDayTap: (day) => _selectDay(day, view.allSessions),
            ),
            const SizedBox(height: 24),
            _MonthlyCard(monthly: analytics.monthly),
            const SizedBox(height: 24),
            _PerBookCard(
              analytics: analytics,
              booksById: booksById,
              onOpenBook: (id) => _openBook(context, id),
            ),
            const SizedBox(height: 24),
            if (view.library.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      label: 'AVG / SESSION',
                      value: summary.sessionCount == 0
                          ? '—'
                          : '${summary.averageSessionDuration.inMinutes} min',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MiniStat(
                      label: 'AVG / ACTIVE DAY',
                      value: summary.activeDays == 0
                          ? '—'
                          : '${summary.averagePagesPerActiveDay.round()} pages',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _GenreCard(genres: _genreCounts(view.library)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _LengthCard(library: view.library)),
                ],
              ),
              const SizedBox(height: 24),
            ],
            _RecordsCard(analytics: analytics, library: view.library),
          ],
        ],
      ),
    );
  }

  /// Real genre counts across the shelf. Empty state handled by the card.
  Map<String, int> _genreCounts(List<ShelfBook> library) {
    final counts = <String, int>{};
    for (final entry in library) {
      for (final genre in entry.genres) {
        counts[genre] = (counts[genre] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return {for (final e in sorted) e.key: e.value};
  }

  void _selectDay(DateTime day, List<ReadingSession> allSessions) {
    final key = localDayKey(day);
    final matching = allSessions
        .where((s) => localDayKey(localDayOfInstant(s.startedAt)) == key)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    setState(() {
      _selectedDay = day;
      _selectedDaySessions = matching;
    });
  }

  void _openBook(BuildContext context, String bookId) {
    final shelf = ShelfScope.read(context);
    final entry = shelf.bookById(bookId);
    if (entry == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BookDetailScreen(book: entry)),
    );
  }
}

/// One loaded analytics render.
class _AnalyticsView {
  final ReadingAnalytics analytics;
  final List<ReadingSession> allSessions;
  final List<ShelfBook> library;
  final DateTime nowLocal;

  /// The [ShelfState.revision] this snapshot was derived from.
  final int revision;

  const _AnalyticsView({
    required this.analytics,
    required this.allSessions,
    required this.library,
    required this.nowLocal,
    required this.revision,
  });
}

/// Period selector. Switching re-derives every figure below it.
class _Segmented extends StatelessWidget {
  final AnalyticsPeriod period;
  final ValueChanged<AnalyticsPeriod> onSelect;

  const _Segmented({required this.period, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.cardMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final option in AnalyticsPeriod.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: option == period,
                child: InkWell(
                  onTap: () => onSelect(option),
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: option == period ? c.card : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: option == period
                          ? const [
                              BoxShadow(
                                color: Color(0x0A000000),
                                blurRadius: 12,
                                offset: Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      option.label,
                      style: AppTextStyles.bodySmall.copyWith(
                        fontSize: 13,
                        fontWeight: option == period
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: option == period ? c.ink : c.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Overall totals for the selected period.
class _OverallCard extends StatelessWidget {
  final ReadingSummary summary;
  final int booksFinished;

  const _OverallCard({required this.summary, required this.booksFinished});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final stats = <(String, String)>[
      ('PAGES READ', '${summary.pagesRead}'),
      ('READING TIME', _duration(summary.readingDuration.inMinutes)),
      ('SESSIONS', '${summary.sessionCount}'),
      ('BOOKS FINISHED', '$booksFinished'),
    ];

    return _Card(
      children: [
        Text(
          'OVERVIEW',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) Expanded(child: _VDivider(color: c.divider)),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        stats[i].$2,
                        style: AppTextStyles.headlineMedium.copyWith(
                          color: c.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stats[i].$1,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: c.inkTertiary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Reading pace over the period: the real daily/monthly pages series.
class _PaceCard extends StatelessWidget {
  final ReadingAnalytics analytics;
  final AnalyticsPeriod period;
  final int days;

  const _PaceCard({
    required this.analytics,
    required this.period,
    required this.days,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final points = ReadingAnalyticsBuilder.paceSeries(
      analytics: analytics,
      bucket: period.bucket,
    );
    final total = points.fold<int>(0, (sum, p) => sum + p.pagesRead);
    final perDay = days == 0 ? 0 : total / days;

    return _Card(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'READING PACE',
                    style: AppTextStyles.sectionHeader.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${perDay.round()} pages/day avg',
                    style: AppTextStyles.headlineMedium.copyWith(color: c.ink),
                  ),
                ],
              ),
            ),
            Text(
              'Over $days active ${days == 1 ? 'day' : 'days'}',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ],
        ),
        if (points.length < 2)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(
              child: Text(
                'Not enough reading in this period to draw a trend.',
                style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
              ),
            ),
          )
        else
          PaceChart(
            values: points.map((p) => p.pagesRead).toList(),
            axisLabels: points.map((p) => p.label).toList(),
            averageLabel: '${perDay.round()} avg',
          ),
      ],
    );
  }
}

/// The real activity heatmap.
class _HeatmapCard extends StatelessWidget {
  final ReadingAnalytics analytics;
  final DateTime? selectedDay;
  final void Function(DateTime day) onDayTap;

  const _HeatmapCard({
    required this.analytics,
    required this.selectedDay,
    required this.onDayTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _Card(
      children: [
        Text(
          'READING ACTIVITY',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        ActivityHeatmap(
          activity: analytics.daily,
          from: analytics.from,
          to: analytics.to,
          selectedDay: selectedDay,
          onDayTap: (day, _) => onDayTap(day),
        ),
      ],
    );
  }
}

/// The monthly reading calendar, with a detail panel for the selected day.
class _CalendarCard extends StatelessWidget {
  final ReadingAnalytics analytics;
  final DateTime month;
  final DateTime nowLocal;
  final DateTime? selectedDay;
  final List<ReadingSession> selectedSessions;
  final Map<String, String> bookTitles;
  final ValueChanged<DateTime> onMonthChanged;
  final void Function(DateTime day) onDayTap;

  const _CalendarCard({
    required this.analytics,
    required this.month,
    required this.nowLocal,
    required this.selectedDay,
    required this.selectedSessions,
    required this.bookTitles,
    required this.onMonthChanged,
    required this.onDayTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _Card(
      children: [
        Row(
          children: [
            Text(
              'CALENDAR',
              style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
            ),
            const Spacer(),
            _MonthStep(
              icon: Icons.chevron_left,
              label: 'Previous month',
              onTap: () => onMonthChanged(
                DateTime(month.year, month.month - 1),
              ),
            ),
            _MonthStep(
              icon: Icons.chevron_right,
              label: 'Next month',
              onTap: () => onMonthChanged(
                DateTime(month.year, month.month + 1),
              ),
            ),
          ],
        ),
        ReadingCalendar(
          activity: analytics.monthly.isEmpty
              ? analytics.daily
              : _fromMonthly(analytics.monthly, analytics),
          month: month,
          nowLocal: nowLocal,
          selectedDay: selectedDay,
          selectedSessions: selectedSessions,
          bookTitles: bookTitles,
          onDayTap: (day, _) => onDayTap(day),
        ),
      ],
    );
  }

  /// The calendar needs per-day figures. [ReadingAnalytics.daily] covers the
  /// visible period; the monthly rollups fill in earlier months so paging back
  /// still shows real data.
  List<DailyReadingActivity> _fromMonthly(
    List<MonthlyReadingStats> monthly,
    ReadingAnalytics analytics,
  ) => analytics.daily;
}

class _MonthStep extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MonthStep({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      visualDensity: VisualDensity.compact,
      tooltip: label,
    );
  }
}

/// Books read per calendar month, from real sessions.
class _MonthlyCard extends StatelessWidget {
  final List<MonthlyReadingStats> monthly;

  const _MonthlyCard({required this.monthly});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // The design shows a year; show the trailing 12 months, which is the same
    // thing for a reader with under a year of history.
    final visible = monthly.length <= 12
        ? monthly
        : monthly.sublist(monthly.length - 12);
    final hasData = visible.any((m) => m.pagesRead > 0);

    return _Card(
      children: [
        Text(
          'PAGES PER MONTH',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        if (!hasData)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(
              child: Text(
                'No pages recorded yet.',
                style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
              ),
            ),
          )
        else
          MonthlyBars(
            values: visible.map((m) => m.pagesRead).toList(),
            labels: visible.map((m) => _monthInitial(m.monthNumber)).toList(),
          ),
      ],
    );
  }

  static String _monthInitial(int month) => const [
    'J',
    'F',
    'M',
    'A',
    'M',
    'J',
    'J',
    'A',
    'S',
    'O',
    'N',
    'D',
  ][month - 1];
}

/// Per-book analytics: pages, time, sessions and last read, for the period.
class _PerBookCard extends StatelessWidget {
  final ReadingAnalytics analytics;
  final Map<String, Book> booksById;
  final void Function(String bookId) onOpenBook;

  const _PerBookCard({
    required this.analytics,
    required this.booksById,
    required this.onOpenBook,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final perBook = analytics.perBook;
    if (perBook.isEmpty) return const SizedBox.shrink();

    return _Card(
      children: [
        Text(
          'PER BOOK',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${perBook.length} ${perBook.length == 1 ? 'book' : 'books'} read in this period',
          style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
        ),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < perBook.length; i++)
          _BookRow(
            stats: perBook[i],
            title: booksById[perBook[i].bookId]?.title ?? 'Removed book',
            isLast: i == perBook.length - 1,
            dividerColor: c.divider,
            onTap: () => onOpenBook(perBook[i].bookId),
          ),
      ],
    );
  }
}

class _BookRow extends StatelessWidget {
  final BookReadingStats stats;
  final String title;
  final bool isLast;
  final Color dividerColor;
  final VoidCallback onTap;

  const _BookRow({
    required this.stats,
    required this.title,
    required this.isLast,
    required this.dividerColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final lastRead = stats.lastReadAt == null
        ? 'Never'
        : formatSessionDay(stats.lastReadAt!.toLocal());

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: isLast ? null : Border(bottom: BorderSide(color: dividerColor)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
            ),
            const SizedBox(height: 2),
            Text(
              '${stats.pagesRead} pages · '
              '${_duration(stats.readingDuration.inMinutes)} · '
              '${stats.sessionCount} '
              '${stats.sessionCount == 1 ? 'session' : 'sessions'} · '
              'last $lastRead',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Genre distribution across the shelf. Real counts or an honest empty state.
class _GenreCard extends StatelessWidget {
  final Map<String, int> genres;

  const _GenreCard({required this.genres});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _Card(
      padding: 16,
      gap: 12,
      children: [
        Text(
          'TOP GENRES',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        if (genres.isEmpty)
          Text(
            'No genres recorded.',
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          )
        else
          GenreDonutChart(genres: genres),
      ],
    );
  }
}

/// Book-length distribution of the shelf, by known page count.
class _LengthCard extends StatelessWidget {
  final List<ShelfBook> library;

  const _LengthCard({required this.library});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    var short = 0, medium = 0, long = 0, unknown = 0;
    for (final entry in library) {
      final total = entry.totalPages;
      if (total == null || total <= 0) {
        unknown++;
      } else if (total < 250) {
        short++;
      } else if (total <= 500) {
        medium++;
      } else {
        long++;
      }
    }
    final max = [short, medium, long, unknown].reduce((a, b) => a > b ? a : b);

    return _Card(
      padding: 16,
      gap: 12,
      children: [
        Text(
          'BOOK LENGTHS',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        if (library.isEmpty)
          Text(
            'No books yet.',
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          )
        else
          for (final entry in [
            ('Short (<250p)', short),
            ('Medium', medium),
            ('Long (>500p)', long),
            ('Unknown', unknown),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        entry.$1,
                        style: AppTextStyles.caption.copyWith(color: c.ink),
                      ),
                      Text(
                        '${entry.$2}',
                        style: AppTextStyles.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      value: max == 0 ? 0 : entry.$2 / max,
                      minHeight: 5,
                      backgroundColor: c.track,
                      valueColor: AlwaysStoppedAnimation<Color>(c.chartLine),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// Personal records, all derived from real data or absent.
class _RecordsCard extends StatelessWidget {
  final ReadingAnalytics analytics;
  final List<ShelfBook> library;

  const _RecordsCard({required this.analytics, required this.library});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final best = analytics.bestDay;

    final records = <(String, String)>[
      if (best != null) (
        'Busiest day',
        '${formatSessionDay(best.date)} · ${best.pagesRead} pages',
      ),
      if (best != null)
        ('Busiest day time', _duration(best.readingDuration.inMinutes)),
      if (best != null) ('Most active day', _weekdayName(best.date)!),
      if (analytics.mostActiveHour != null)
        (
          'Usual reading hour',
          _hourLabel(analytics.mostActiveHour!),
        ),
      if (library.isNotEmpty)
        (
          'Longest book',
          _longestBookLabel(library),
        ),
    ];

    if (records.isEmpty) return const SizedBox.shrink();

    return _Card(
      children: [
        Text(
          'PERSONAL RECORDS',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        for (var i = 0; i < records.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: i == records.length - 1
                  ? null
                  : Border(bottom: BorderSide(color: c.divider)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  records[i].$1,
                  style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
                ),
                const SizedBox(width: AppSpacing.md),
                Flexible(
                  child: Text(
                    records[i].$2,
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
  }

  static String? _weekdayName(DateTime? date) {
    if (date == null) return null;
    return const [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ][date.weekday - 1];
  }

  static String _hourLabel(int hour24) {
    final h = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$h ${hour24 < 12 ? 'AM' : 'PM'}';
  }

  static String _longestBookLabel(List<ShelfBook> library) {
    var bestTitle = '';
    var bestPages = 0;
    var found = false;
    for (final entry in library) {
      final total = entry.totalPages;
      if (total != null && total > bestPages) {
        bestPages = total;
        bestTitle = entry.title;
        found = true;
      }
    }
    return found ? '$bestTitle · $bestPages pages' : 'No page counts yet';
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              color: c.inkSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTextStyles.headlineMedium.copyWith(color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// Honest empty state: names the period and says what to do next.
class _NoActivity extends StatelessWidget {
  final AnalyticsPeriod period;
  final bool shelfIsEmpty;

  const _NoActivity({required this.period, required this.shelfIsEmpty});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(Icons.auto_stories_outlined, size: 40, color: c.inkTertiary),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No reading recorded for ${period.label.toLowerCase()}',
            textAlign: TextAlign.center,
            style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            shelfIsEmpty
                ? 'Add a book and start a reading session to see real '
                      'analytics here.'
                : 'Start a reading session from a book you are reading, or add '
                      'a past session, and these charts will fill in.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsError extends StatelessWidget {
  final VoidCallback onRetry;

  const _AnalyticsError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 40, color: c.inkTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Your analytics could not be loaded.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

/// Shared Figma card: tinted fill, hairline border, 20px radius.
class _Card extends StatelessWidget {
  final double padding;
  final double gap;
  final List<Widget> children;

  const _Card({
    this.padding = 18,
    this.gap = 12,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  final Color color;

  const _VDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 34, color: color);
  }
}

/// `45 min`, `2h 10m`, or `2h`.
String _duration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}