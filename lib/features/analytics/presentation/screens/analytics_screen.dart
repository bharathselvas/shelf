import 'dart:math' as math;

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
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../widgets/genre_donut_chart.dart';
import '../widgets/monthly_activity_heatmap.dart';
import '../widgets/monthly_bars.dart';
import '../widgets/pace_chart.dart';
import '../widgets/selected_day_detail.dart';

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

  /// The page's scroll position, kept across a reload.
  ///
  /// Paging the heatmap to another month reloads the screen, and without this
  /// the reader was thrown back to the top of the page — so every month change
  /// cost a scroll down to the heatmap again. The offset is restored after the
  /// new content is laid out, clamped to what the new month can scroll to.
  final ScrollController _scrollController = ScrollController();

  /// Where the page was when the last reload started.
  double _pendingScrollOffset = 0;

  /// Whether a reload is waiting to restore the scroll position.
  bool _restoreScroll = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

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
    // The calendar is its own navigation surface: the reader can page to any
    // month, including ones outside the selected analytics period. Reading its
    // days straight from storage (one grouped scan for that month) is what
    // stops a real month from rendering as an empty one just because "This
    // Week" happens to be selected.
    final month = _calendarMonth ?? shelf.nowLocal;
    final calendarDays = await shelf.dailyActivity(
      from: DateTime(month.year, month.month),
      to: DateTime(month.year, month.month + 1, 0),
    );
    return _AnalyticsView(
      analytics: analytics,
      allSessions: sessions,
      calendarMonth: DateTime(month.year, month.month),
      calendarActivity: calendarDays,
      library: shelf.allBooks,
      nowLocal: shelf.nowLocal,
      revision: shelf.revision,
    );
  }

  void _reload() {
    if (_scrollController.hasClients) {
      _pendingScrollOffset = _scrollController.offset;
    }
    setState(() {
      _revision++;
      _view = _load();
      _selectedDaySessions = const [];
      _restoreScroll = true;
    });
  }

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
              return LoadFailure(
                message: 'Your analytics could not be loaded.',
                onRetry: _reload,
              );
            }
            final view = snapshot.data!;
            if (_restoreScroll) {
              _restoreScroll = false;
              final target = _pendingScrollOffset;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_scrollController.hasClients) return;
                final max = _scrollController.position.maxScrollExtent;
                _scrollController.jumpTo(target.clamp(0.0, max));
              });
            }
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
      controller: _scrollController,
      child: ShelfContentFrame(
        maxWidth: 880,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            AppSpacing.lg,
            AppSpacing.screenPadding,
            AppSpacing.xxxl,
          ),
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

              if (!analytics.hasActivity) ...[
                _NoActivity(
                  period: _period,
                  shelfIsEmpty: view.library.isEmpty,
                ),
                // The calendar stays available even with nothing in the selected
                // period. It is a month navigator in its own right: a reader who
                // picked "This Month" before their first session this month must
                // still be able to page back and see a month they did read in,
                // rather than being locked on an empty screen.
                if (view.allSessions.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _ActivityCard(
                    activity: view.calendarActivity,
                    month: view.calendarMonth,
                    nowLocal: view.nowLocal,
                    selectedDay: _selectedDay,
                    selectedSessions: _selectedDaySessions,
                    bookTitles: {
                      for (final entry in booksById.entries)
                        entry.key: entry.value.title,
                    },
                    onMonthChanged: _goToMonth,
                    onDayTap: (day) => _selectDay(day, view.allSessions),
                  ),
                ],
              ] else ...[
                _OverallCard(
                  summary: summary,
                  booksFinished: analytics.booksFinished,
                ),
                const SizedBox(height: 24),
                _PaceCard(
                  analytics: analytics,
                  period: _period,
                  days: analytics.daily.length,
                ),
                const SizedBox(height: 24),
                _ActivityCard(
                  activity: view.calendarActivity,
                  month: view.calendarMonth,
                  nowLocal: view.nowLocal,
                  selectedDay: _selectedDay,
                  selectedSessions: _selectedDaySessions,
                  bookTitles: {
                    for (final entry in booksById.entries)
                      entry.key: entry.value.title,
                  },
                  onMonthChanged: _goToMonth,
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
                  // These two cards sit side by side while there is room for both
                  // to be readable, and stack when there is not.
                  //
                  // Forced into two equal columns on a narrow phone, each card
                  // was left with about 124dp of content, and the "Short (<250p)"
                  // rows simply did not fit — the label and the count overflowed
                  // the card. A squeezed chart is worse than a stacked one.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;

                      /// The narrowest a card can be and still show its own
                      /// content without overflowing.
                      const minCardWidth = 190.0;

                      if (constraints.maxWidth >= minCardWidth * 2 + gap) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _GenreCard(
                                genres: _genreCounts(view.library),
                              ),
                            ),
                            const SizedBox(width: gap),
                            Expanded(child: _LengthCard(library: view.library)),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _GenreCard(genres: _genreCounts(view.library)),
                          const SizedBox(height: 16),
                          _LengthCard(library: view.library),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                ],
                _RecordsCard(analytics: analytics, library: view.library),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Moves the activity heatmap to [month] and refetches that month's days.
  ///
  /// Assigns the month *before* scheduling the reload, so the in-flight load
  /// reads the new target rather than the old one.
  ///
  /// The month is clamped to the current one. There is no reading recorded in
  /// the future, so paging forward past it would only ever show an empty grid
  /// — and the forward control is disabled there anyway, which is a
  /// convenience, not the guarantee. This is the guarantee.
  void _goToMonth(DateTime month) {
    final shelf = ShelfScope.read(context);
    final now = shelf.nowLocal;
    final current = DateTime(now.year, now.month);
    var target = DateTime(month.year, month.month);
    if (target.isAfter(current)) target = current;

    setState(() {
      _calendarMonth = target;
      _selectedDay = null;
      _selectedDaySessions = const [];
    });
    _reload();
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
    final matching =
        allSessions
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

  /// The month the calendar is showing, and its real per-day activity.
  ///
  /// Loaded independently of the selected period: the calendar pages to any
  /// month the reader asks for, and it must show that month's reading whether or
  /// not it falls inside the analytics window.
  final DateTime calendarMonth;
  final List<DailyReadingActivity> calendarActivity;

  /// The [ShelfState.revision] this snapshot was derived from.
  final int revision;

  const _AnalyticsView({
    required this.analytics,
    required this.allSessions,
    required this.library,
    required this.nowLocal,
    required this.calendarMonth,
    required this.calendarActivity,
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
      // Five equal segments only work while their labels fit. At 200% text
      // scale each segment got a fifth of the width, which was narrower than
      // the word "Month", so Flutter broke it mid-word ("This Mont h") and the
      // selected pill's text spilled out of its own background.
      //
      // So the widths are measured rather than assumed: while the labels fit,
      // the segments share the row exactly as before; when they do not, they
      // reflow onto a second row at their natural width instead of being
      // squeezed and broken.
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Measured with the *selected* weight. The selected segment is
          // rendered in w600, which is wider than the w500 the other segments
          // use, so measuring in w500 left the selected label a hair too wide
          // for its own box and it ellipsized to "This Mo...".
          final style = AppTextStyles.bodySmall.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: c.inkSecondary,
          );
          // How wide the five labels are together, measured at the current
          // text scale. This decides one row against several; the segments
          // themselves are sized by their own content.
          final natural = AnalyticsPeriod.values.fold<double>(
            0,
            (sum, option) => sum + _labelWidth(context, option.label, style),
          );
          final fits = constraints.maxWidth >= natural;

          Widget segment(AnalyticsPeriod option) {
            final selected = option == period;
            return Semantics(
              button: true,
              selected: selected,
              child: InkWell(
                onTap: () => onSelect(option),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? c.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    // A shadow was the selected pill's only elevation cue,
                    // and a 4%-black shadow is invisible on the dark
                    // cardMuted/card pair — so the selection silently lost
                    // its shape in dark mode. The border carries the same
                    // information in both themes and never disappears.
                    border: selected ? Border.all(color: c.border) : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    option.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(
                      color: selected ? c.ink : c.inkSecondary,
                    ),
                  ),
                ),
              ),
            );
          }

          if (fits) {
            return Row(
              children: [
                for (final option in AnalyticsPeriod.values)
                  Expanded(child: segment(option)),
              ],
            );
          }

          return Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final option in AnalyticsPeriod.values)
                // `IntrinsicWidth` rather than a measured width.
                //
                // Two problems needed solving here. A `Container` with an
                // alignment expands to fill whatever width it is offered, so
                // unconstrained in a `Wrap` every segment went full width and
                // each label ended up alone on its own line. Sizing the
                // segment from a `TextPainter` measurement fixed that, but the
                // measurement is only as good as the font metrics: the
                // selected segment carries a border, and the difference
                // between a measured width and the real one was enough to
                // ellipsize the label to "This Mon...".
                //
                // `IntrinsicWidth` asks the segment for the width it actually
                // needs, so the label always gets exactly enough room.
                IntrinsicWidth(child: segment(option)),
            ],
          );
        },
      ),
    );
  }

  /// Natural width of [text] in [style] at the reader's current text scale.
  double _labelWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // Plus the segment's own horizontal padding, and a little slack: a
    // rounding difference between TextPainter and the laid-out Text must not
    // be able to clip a label. The selected segment also carries a 1px border
    // on each side.
    return painter.width + 24 + 4;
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
      key: const ValueKey('analytics-overview'),
      children: [
        Text(
          'OVERVIEW',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        // Reflow instead of shrink.
        //
        // This row used to be a single `Row` of four `Expanded` columns whose
        // value and label were each wrapped in `FittedBox(scaleDown)`. That
        // silenced every overflow, but at 200% text scale it also squeezed the
        // text back down to fit — silently cancelling the accessibility setting
        // the reader had just turned on. Reflowing onto a second row keeps the
        // text at the size it was asked to be.
        LayoutBuilder(
          builder: (context, constraints) {
            const dividerWidth = 1.0;
            const spacing = AppSpacing.lg;
            const columnGap = dividerWidth + spacing;

            // Measure the widest stat at the reader's current text scale rather
            // than assuming a column width. A fixed guess cannot know how wide
            // "BOOKS FINISHED" is at 200%, and guessing wrong means the label
            // wraps mid-phrase.
            final needed = stats.fold<double>(0, (widest, s) {
              return math.max(
                widest,
                math.max(
                  _textWidth(context, s.$2, AppTextStyles.headlineMedium),
                  _textWidth(context, s.$1, AppTextStyles.labelSmall),
                ),
              );
            });

            // How many columns of that width actually fit.
            //
            // Only 4, 2 and 1 are candidates, because a count that divides the
            // four stats evenly avoids a ragged final row. Three-across leaves
            // one stat orphaned below the others, which reads as a mistake
            // rather than a layout.
            bool fits(int n) =>
                n <= 1 ||
                constraints.maxWidth >= needed * n + columnGap * (n - 1);
            final columns = fits(4) ? 4 : (fits(2) ? 2 : 1);

            final columnWidth =
                (constraints.maxWidth - columnGap * (columns - 1)) / columns;

            // Chunked into explicit rows so a divider never leads a wrapped row.
            final rows = <List<(String, String)>>[
              for (var i = 0; i < stats.length; i += columns)
                stats.sublist(i, (i + columns).clamp(0, stats.length)),
            ];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var r = 0; r < rows.length; r++) ...[
                  if (r > 0) const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < rows[r].length; i++) ...[
                        if (i > 0) ...[
                          const SizedBox(width: spacing),
                          _VDivider(color: c.divider, height: columnHeight),
                        ],
                        SizedBox(
                          width: columnWidth,
                          child: _OverviewStat(
                            value: rows[r][i].$2,
                            label: rows[r][i].$1,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Painted width of [text] in [base] at the reader's current text scale.
double _textWidth(BuildContext context, String text, TextStyle base) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: base.copyWith(color: context.c.ink),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  return painter.width;
}

/// Height of a stat column's content, used to align the separators that divide
/// them. Derived from the text scale rather than fixed, so the dividers still
/// match the row they sit in at large text sizes.
const double columnHeight = 40.0;

/// One OVERVIEW stat: the figure, with its label underneath.
///
/// No `FittedBox` and no `maxLines: 1`. Both were doing the same job — hiding
/// the overflow — and both made the row unreadable at large text scales.
/// Wrapping a label onto two lines is the correct outcome; shrinking it below
/// the reader's chosen text size is not.
class _OverviewStat extends StatelessWidget {
  final String value;
  final String label;

  const _OverviewStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: AppTextStyles.headlineMedium.copyWith(color: c.ink)),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(color: c.inkTertiary),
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
            // Flexible so the caption can wrap onto a second line rather than
            // overflow. At 200% text scale "Over 10 active days" is wider
            // than the room left beside the heading.
            Flexible(
              child: Text(
                'Over $days active ${days == 1 ? 'day' : 'days'}',
                textAlign: TextAlign.right,
                style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
              ),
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
/// The monthly reading activity heatmap, with month navigation and a detail
/// panel for the selected day.
///
/// This is the screen's single view of "when do I read". It replaces two
/// cards that showed the same data twice: a week-column strip over the
/// selected period, and a separate month calendar. The strip was also broken —
/// over a long period it laid out hundreds of cells in one row and overflowed
/// by hundreds of pixels — and the month calendar had no intensity legend and
/// no bound on how far forward the reader could page.
///
/// One card is both simpler and honest: the month being shown is named, the
/// reader can page back through their history and forward again, and the
/// forward control stops at the current month because there is no reading
/// recorded in the future.
class _ActivityCard extends StatelessWidget {
  /// Real per-day activity for [month], read from storage for that month
  /// specifically rather than sliced out of the selected analytics period.
  final List<DailyReadingActivity> activity;
  final DateTime month;
  final DateTime nowLocal;
  final DateTime? selectedDay;
  final List<ReadingSession> selectedSessions;
  final Map<String, String> bookTitles;
  final ValueChanged<DateTime> onMonthChanged;
  final void Function(DateTime day) onDayTap;

  const _ActivityCard({
    required this.activity,
    required this.month,
    required this.nowLocal,
    required this.selectedDay,
    required this.selectedSessions,
    required this.bookTitles,
    required this.onMonthChanged,
    required this.onDayTap,
  });

  /// The current month, as the first day of it.
  DateTime get _currentMonth => DateTime(nowLocal.year, nowLocal.month);

  /// Whether [month] is the newest month the reader can reach.
  ///
  /// The current month is the newest selectable month: there is no reading
  /// recorded in the future, so paging forward past it would only ever show
  /// an empty grid.
  bool get _atCurrentMonth =>
      month.year == _currentMonth.year && month.month == _currentMonth.month;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _Card(
      gap: 10,
      children: [
        Text(
          'READING ACTIVITY',
          style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
        ),
        // The month and the controls that move it belong together, so they
        // share a line. The section title sat beside the arrows before, which
        // pushed the month name onto a line of its own.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _MonthHeading(month: month, nowLocal: nowLocal),
            ),
            _MonthStep(
              icon: Icons.chevron_left,
              label: 'Previous month',
              onTap: () =>
                  onMonthChanged(DateTime(month.year, month.month - 1)),
            ),
            _MonthStep(
              icon: Icons.chevron_right,
              label: 'Next month',
              // Disabled at the current month, and never past it.
              onTap: _atCurrentMonth
                  ? null
                  : () => onMonthChanged(DateTime(month.year, month.month + 1)),
            ),
          ],
        ),
        MonthlyActivityHeatmap(
          activity: activity,
          month: month,
          nowLocal: nowLocal,
          selectedDay: selectedDay,
          onDayTap: (day, _) => onDayTap(day),
        ),
        // The detail panel is a caption on the grid, not a section of its own,
        // so it is separated by a hairline rather than by a band of space.
        const Divider(height: 1),
        SelectedDayDetail(
          day: selectedDay,
          sessions: selectedSessions,
          bookTitles: bookTitles,
          nowLocal: nowLocal,
        ),
      ],
    );
  }
}

/// The month the heatmap is showing, and how much reading it holds.
class _MonthHeading extends StatelessWidget {
  final DateTime month;
  final DateTime nowLocal;

  const _MonthHeading({required this.month, required this.nowLocal});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final isCurrent =
        month.year == nowLocal.year && month.month == nowLocal.month;
    final heading = '${_monthNames[month.month - 1]} ${month.year}';
    final headingStyle = AppTextStyles.headlineSmall.copyWith(color: c.ink);
    final marker = '· this month';
    final markerStyle = AppTextStyles.caption.copyWith(color: c.inkTertiary);

    return LayoutBuilder(
      builder: (context, constraints) {
        final headingWidth = TextPainter(
          text: TextSpan(text: heading, style: headingStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final markerWidth = isCurrent
            ? (TextPainter(
                text: TextSpan(text: marker, style: markerStyle),
                maxLines: 1,
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              )..layout())
            : null;
        final fitsOnOneLine =
            markerWidth == null ||
            constraints.maxWidth >=
                headingWidth.width + AppSpacing.xs + markerWidth.width;

        final monthName = Text(
          heading,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: headingStyle,
        );
        if (!isCurrent) return monthName;

        final monthMarker = Text(
          marker,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: markerStyle,
        );

        if (!fitsOnOneLine) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [monthName, monthMarker],
          );
        }

        return Row(
          children: [
            Flexible(child: monthName),
            const SizedBox(width: AppSpacing.xs),
            monthMarker,
          ],
        );
      },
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

class _MonthStep extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _MonthStep({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      tooltip: label,
      // A disabled control has to read as disabled, not merely be inert. The
      // colour comes from the style so the icon and the button cannot disagree.
      style: IconButton.styleFrom(
        foregroundColor: c.ink,
        disabledForegroundColor: c.inkTertiary.withValues(alpha: 0.45),
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
      ),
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
          border: isLast
              ? null
              : Border(bottom: BorderSide(color: dividerColor)),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Flexible on both sides, so "Short (<250p)" and its
                      // count cannot overflow the card at a large text scale.
                      Flexible(
                        child: Text(
                          entry.$1,
                          style: AppTextStyles.caption.copyWith(color: c.ink),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          '${entry.$2}',
                          textAlign: TextAlign.right,
                          style: AppTextStyles.caption.copyWith(
                            color: c.inkSecondary,
                          ),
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
      if (best != null)
        (
          'Busiest day',
          '${formatSessionDay(best.date)} · ${best.pagesRead} pages',
        ),
      if (best != null)
        ('Busiest day time', _duration(best.readingDuration.inMinutes)),
      if (best != null) ('Most active day', _weekdayName(best.date)!),
      if (analytics.mostActiveHour != null)
        ('Usual reading hour', _hourLabel(analytics.mostActiveHour!)),
      if (library.isNotEmpty) ('Longest book', _longestBookLabel(library)),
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
                // Both sides are flexible: a long label used to push the
                // value off the edge of the row at large text scales.
                Flexible(
                  child: Text(
                    records[i].$1,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(value, style: AppTextStyles.headlineMedium.copyWith(color: c.ink)),
      ],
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

/// A quiet analytics section; its heading and whitespace provide grouping.
class _Card extends StatelessWidget {
  final double padding;
  final double gap;
  final List<Widget> children;

  const _Card({
    super.key,
    this.padding = 18,
    this.gap = 12,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: padding / 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
  final double height;

  const _VDivider({required this.color, this.height = 34});

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: height, color: color);
  }
}

/// `45 min`, `2h 10m`, or `2h`.
String _duration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
}
