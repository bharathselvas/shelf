import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/material.dart';

import '../../../../core/widgets/shelf_segmented.dart';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/state/goal_coordinator.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/platform/share_origin.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_goal.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/analytics_selector.dart';
import '../../../../domain/services/book_source_selector.dart';
import '../../../session/presentation/screens/reading_history_screen.dart';
import '../../../session/presentation/screens/reading_session_screen.dart';
import '../../../shelf/presentation/screens/shelf_screen.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../goals/presentation/screens/goals_screen.dart';
import '../../../profile/presentation/screens/profile_screen.dart';
import '../widgets/genre_donut_chart.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_dialogs.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  AnalyticsPeriodView _period = AnalyticsPeriodView.month;
  int _offset = 0;
  final ScrollController _scroll = ScrollController();
  final ScreenshotController _shareCapture = ScreenshotController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<List<ReadingSession>>? _sessionsFuture;
  Future<List<ReadingGoal>>? _goalsFuture;
  int _loadedRevision = -1;

  /// The reads behind this screen, made once per library revision.
  ///
  /// Building the future inside `build` re-queried the database on every
  /// rebuild — switching Week/Month flashed a spinner and re-read every
  /// session. Now a read happens when the library actually changes, or when the
  /// reader asks to retry.
  Future<List<ReadingSession>> _sessions(ShelfState shelf) {
    if (_sessionsFuture == null || _loadedRevision != shelf.revision) {
      _loadedRevision = shelf.revision;
      _sessionsFuture = shelf.allSessions();
      _goalsFuture = shelf.libraryContentSupported
          ? shelf.goals()
          : Future.value(const <ReadingGoal>[]);
    }
    return _sessionsFuture!;
  }

  void _retry() => setState(() => _sessionsFuture = null);

  AnalyticsSnapshot? _snapshot;
  Object? _snapshotKey;

  /// The period's figures, recomputed only when the library, the period or
  /// the offset changes — not on every rebuild (a scroll-to, a share tap).
  AnalyticsSnapshot _snapshotFor(
    ShelfState shelf,
    List<ReadingSession> sessions,
  ) {
    final key = (shelf.revision, _period, _offset, identityHashCode(sessions));
    final cached = _snapshot;
    if (cached != null && _snapshotKey == key) return cached;
    _snapshotKey = key;
    return _snapshot = AnalyticsSelector.compute(
      sessions: sessions,
      library: shelf.allBooks,
      period: _period,
      now: shelf.nowLocal,
      offset: _offset,
    );
  }

  void _selectPeriod(AnalyticsPeriodView period) {
    Haptics.selection();
    setState(() {
      _period = period;
      _offset = 0;
    });
  }

  void _movePeriod(int delta) {
    if (_period == AnalyticsPeriodView.allTime) return;
    Haptics.selection();
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    setState(() => _offset += delta);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        final max = _scroll.position.maxScrollExtent;
        _scroll.jumpTo(offset.clamp(0.0, max));
      }
    });
  }

  Future<void> _startReading(ShelfState shelf) async {
    final active = shelf.activeSession;
    final book = active == null
        ? shelf.currentlyReading ??
              (shelf.wantToReadBooks.isEmpty
                  ? null
                  : shelf.wantToReadBooks.first)
        : shelf.bookById(active.bookId);
    if (book == null) {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => const ShelfScreen()));
      return;
    }
    if (active == null) {
      await shelf.startReadingSession(book.id);
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ReadingSessionScreen(bookId: book.id)),
    );
  }

  Future<void> _exportCsv(ShelfState shelf) async {
    final messenger = ScaffoldMessenger.of(context);
    final String? path;
    try {
      path = await _writeCsv(shelf);
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Export failed. Please try again.')),
      );
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(path == null ? 'Export cancelled' : 'Analytics exported'),
      ),
    );
  }

  /// Builds the CSV and asks the reader where to save it. Returns the saved
  /// path, or null if the reader cancelled.
  Future<String?> _writeCsv(ShelfState shelf) async {
    final sessions = await shelf.allSessions();
    final books = {for (final book in shelf.allBooks) book.id: book};
    final lines = <String>[
      'type,id,date,book,title,start_page,end_page,pages,duration_minutes,source,price,currency',
    ];
    for (final session in sessions) {
      final book = books[session.bookId];
      lines.add(
        [
          'session',
          _csv(session.id),
          _csv(session.startedAt.toUtc().toIso8601String()),
          _csv(session.bookId),
          _csv(book?.title ?? ''),
          session.startPage,
          session.endPage,
          session.pagesRead,
          session.duration.inMinutes,
          '',
          '',
          '',
        ].join(','),
      );
    }
    for (final entry in shelf.allBooks) {
      if (entry.book.price == null) continue;
      lines.add(
        [
          'spending',
          _csv(entry.id),
          _csv(entry.book.acquiredDate?.toUtc().toIso8601String() ?? ''),
          _csv(entry.id),
          _csv(entry.title),
          '',
          '',
          '',
          '',
          _csv(entry.book.source),
          entry.book.price,
          _csv(entry.book.currency),
        ].join(','),
      );
    }
    final csv = '${lines.join('\n')}\n';
    return FilePicker.platform.saveFile(
      dialogTitle: 'Export Shelf analytics',
      fileName:
          'shelf-analytics-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv',
      type: FileType.custom,
      allowedExtensions: const ['csv'],
      bytes: Uint8List.fromList(utf8.encode(csv)),
    );
  }

  String _csv(Object? value) {
    final text = value?.toString() ?? '';
    if (!text.contains(',') && !text.contains('"') && !text.contains('\n')) {
      return text;
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  @override
  Widget build(BuildContext context) {
    final viewportWidth = MediaQuery.sizeOf(context).width;
    if (!viewportWidth.isFinite || viewportWidth <= 0) {
      return const SizedBox.shrink();
    }
    final shelf = ShelfScope.of(context);
    final c = context.c;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: FutureBuilder<List<ReadingSession>>(
          future: _sessions(shelf),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator.adaptive());
            }
            if (snapshot.hasError) {
              return LoadFailure(
                message: 'Your analytics could not be loaded.',
                onRetry: _retry,
              );
            }
            final sessions = snapshot.data ?? const [];
            final snapshotData = _snapshotFor(shelf, sessions);
            return CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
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
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Analytics',
                                  style: AppTextStyles.editorialTitle.copyWith(
                                    color: c.ink,
                                    fontSize: 32,
                                  ),
                                ),
                              ),
                              ShelfMoreButton<String>(
                                tooltip: 'Analytics menu',
                                actions: () => const [
                                  ShelfAction('export', 'Export data as CSV'),
                                ],
                                onSelected: (_) => _exportCsv(shelf),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          _PeriodSelector(
                            period: _period,
                            offset: _offset,
                            onSelect: _selectPeriod,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _RangeRow(
                            snapshot: snapshotData,
                            onPrevious: () => _movePeriod(-1),
                            onNext: () => _movePeriod(1),
                            canNext: _offset < 0,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          if (snapshotData.sessions.isEmpty)
                            _AnalyticsEmptyState(
                              shelf: shelf,
                              snapshot: snapshotData,
                              allSessions: sessions,
                              onStart: () => _startReading(shelf),
                              onAddPast: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => const ReadingHistoryScreen(),
                                ),
                              ),
                              onJumpToLast: (session) => setState(() {
                                final local = session.startedAt.toLocal();
                                if (_period == AnalyticsPeriodView.month) {
                                  _offset =
                                      (local.year - shelf.nowLocal.year) * 12 +
                                      local.month -
                                      shelf.nowLocal.month;
                                } else if (_period ==
                                    AnalyticsPeriodView.year) {
                                  _offset = local.year - shelf.nowLocal.year;
                                }
                              }),
                            )
                          else ...[
                            _HeroSummary(
                              snapshot: snapshotData,
                              library: shelf.allBooks,
                              now: shelf.nowLocal,
                              onShare: (origin) => _shareRecap(
                                origin,
                                snapshotData,
                                shelf.allBooks,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _ReadingCharts(
                              snapshot: snapshotData,
                              library: shelf.allBooks,
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _InsightsCard(
                              snapshot: snapshotData,
                              allSessions: sessions,
                              library: shelf.allBooks,
                              now: shelf.nowLocal,
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _HabitsCard(snapshot: snapshotData),
                            const SizedBox(height: AppSpacing.xl),
                            _GoalAndBooksCard(
                              snapshot: snapshotData,
                              allSessions: sessions,
                              goals: _goalsFuture!,
                              library: shelf.allBooks,
                              now: shelf.nowLocal,
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _SpendingSection(
                              library: shelf.allBooks,
                              snapshot: snapshotData,
                              onSourceSelected: (source) =>
                                  Navigator.of(context).push<void>(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ShelfScreen(sourceFilter: source),
                                    ),
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Shares the period as a square image, rendered offscreen: the on-screen
  /// hero already shows these numbers, and a second copy of them on screen
  /// (as there used to be, to have something to capture) was just noise.
  Future<void> _shareRecap(
    Rect? origin,
    AnalyticsSnapshot snapshot,
    List<ShelfBook> library,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await _shareCapture.captureFromWidget(
        Directionality(
          textDirection: Directionality.of(context),
          child: MediaQuery.withNoTextScaling(
            child: ShareRecapCard(snapshot: snapshot, library: library),
          ),
        ),
        context: context,
        pixelRatio: 3,
        delay: const Duration(milliseconds: 50),
        targetSize: const Size.square(ShareRecapCard.side),
      );
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/shelf-analytics-recap.png');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'My Shelf reading recap',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not share the recap.')),
      );
    }
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({
    required this.period,
    required this.offset,
    required this.onSelect,
  });

  final AnalyticsPeriodView period;
  final int offset;
  final ValueChanged<AnalyticsPeriodView> onSelect;

  @override
  Widget build(BuildContext context) {
    return ShelfSegmented<AnalyticsPeriodView>(
      values: AnalyticsPeriodView.values,
      proportional: false,
      selected: period,
      onChanged: onSelect,
      labelOf: (option) => switch (option) {
        AnalyticsPeriodView.week => 'Week',
        AnalyticsPeriodView.month => 'Month',
        AnalyticsPeriodView.year => 'Year',
        AnalyticsPeriodView.allTime => 'All',
      },
    );
  }
}

/// The x-axis label under one bar.
///
/// A month has ~31 bars: a weekday letter under each ran together into
/// "T FrS S MT WT". Days of the month are marked weekly instead (1, 8, 15…),
/// the way iOS Health labels a month.
@visibleForTesting
String axisLabelFor(AnalyticsPeriodView period, DateTime date) =>
    switch (period) {
      AnalyticsPeriodView.week => DateFormat.E().format(date),
      AnalyticsPeriodView.month => (date.day - 1) % 7 == 0 ? '${date.day}' : '',
      AnalyticsPeriodView.year => DateFormat.MMM().format(date),
      _ => '${date.year}',
    };

/// What a screen reader says for one bar: always the full date or period.
@visibleForTesting
String spokenLabelFor(AnalyticsPeriodView period, DateTime date) =>
    switch (period) {
      AnalyticsPeriodView.week ||
      AnalyticsPeriodView.month => DateFormat.MMMMEEEEd().format(date),
      AnalyticsPeriodView.year => DateFormat.yMMMM().format(date),
      _ => '${date.year}',
    };

/// The period a snapshot covers, as the range row and the share image name it.
String rangeLabel(AnalyticsSnapshot snapshot) => switch (snapshot.period) {
  AnalyticsPeriodView.allTime =>
    '${DateFormat.yMMMd().format(snapshot.range.from)} – '
        '${DateFormat.yMMMd().format(snapshot.range.to)}',
  AnalyticsPeriodView.year => '${snapshot.range.from.year}',
  AnalyticsPeriodView.month => DateFormat.yMMMM().format(snapshot.range.from),
  _ =>
    '${DateFormat.MMMd().format(snapshot.range.from)} – '
        '${DateFormat.MMMd().format(snapshot.range.to)}',
};

class _RangeRow extends StatelessWidget {
  const _RangeRow({
    required this.snapshot,
    required this.onPrevious,
    required this.onNext,
    required this.canNext,
  });

  final AnalyticsSnapshot snapshot;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final bool canNext;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final range = rangeLabel(snapshot);
    return Row(
      children: [
        if (snapshot.period != AnalyticsPeriodView.allTime)
          IconButton(
            tooltip: snapshot.period == AnalyticsPeriodView.month
                ? 'Previous month'
                : 'Previous period',
            onPressed: onPrevious,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(AppIcons.chevronLeft),
          ),
        Expanded(
          child: Text(
            range,
            textAlign: snapshot.period == AnalyticsPeriodView.allTime
                ? TextAlign.start
                : TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
        ),
        if (snapshot.period != AnalyticsPeriodView.allTime)
          IconButton(
            tooltip: snapshot.period == AnalyticsPeriodView.month
                ? 'Next month'
                : 'Next period',
            onPressed: canNext ? onNext : null,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(AppIcons.chevronRight),
          ),
      ],
    );
  }
}

class _AnalyticsEmptyState extends StatelessWidget {
  const _AnalyticsEmptyState({
    required this.shelf,
    required this.snapshot,
    required this.allSessions,
    required this.onStart,
    required this.onAddPast,
    required this.onJumpToLast,
  });

  final ShelfState shelf;
  final AnalyticsSnapshot snapshot;
  final List<ReadingSession> allSessions;
  final VoidCallback onStart;
  final VoidCallback onAddPast;
  final ValueChanged<ReadingSession> onJumpToLast;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final last = allSessions.isEmpty
        ? null
        : (allSessions.toList()
                ..sort((a, b) => b.startedAt.compareTo(a.startedAt)))
              .first;
    return _Card(
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(AppIcons.graphSquare, color: c.primary, size: 32),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            switch (snapshot.period) {
              AnalyticsPeriodView.week => 'No reading recorded for this week',
              AnalyticsPeriodView.month => 'No reading recorded for this month',
              AnalyticsPeriodView.year => 'No reading recorded for this year',
              AnalyticsPeriodView.allTime => 'No reading recorded',
            },
            textAlign: TextAlign.center,
            style: AppTextStyles.titleLarge.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'This period is quiet. Your next session will bring it to life.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
          if (last != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Your last session was on '
              '${DateFormat.yMMMd().format(last.startedAt.toLocal())}',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
            TextButton(
              onPressed: () => onJumpToLast(last),
              child: const Text('Jump to that period'),
            ),
          ],
          if (allSessions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            InkWell(
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ),
              child: Text(
                'Reading activity · View heatmap',
                style: AppTextStyles.bodyMedium.copyWith(color: c.primary),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: onStart,
                  child: const Text('Start a reading session'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: onAddPast,
                  child: const Text('Add a past session'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The shareable recap: a square card naming the period and its numbers.
@visibleForTesting
class ShareRecapCard extends StatelessWidget {
  const ShareRecapCard({
    super.key,
    required this.snapshot,
    required this.library,
  });

  final AnalyticsSnapshot snapshot;
  final List<ShelfBook> library;

  /// Logical side of the square image (1080px at 3x).
  static const double side = 360;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final books = finishedInPeriod(snapshot, library);
    final stats = <(String, String)>[
      ('${snapshot.pagesRead}', 'pages'),
      ('${snapshot.sessions.length}', 'sessions'),
      ('$books', 'finished'),
      ('${snapshot.streak.current}', 'day streak'),
    ];
    return Container(
      width: side,
      height: side,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.primaryContainer, c.card],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Shelf · ${rangeLabel(snapshot)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelLarge.copyWith(
              color: c.onPrimaryContainer,
            ),
          ),
          const Spacer(),
          Text(
            _duration(snapshot.readingTime.inMinutes),
            style: AppTextStyles.displayLarge.copyWith(
              color: c.ink,
              fontSize: 56,
              height: 1,
            ),
          ),
          Text(
            'of reading',
            style: AppTextStyles.bodyLarge.copyWith(color: c.inkSecondary),
          ),
          const Spacer(),
          Row(
            children: [
              for (final (value, label) in stats)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        style: AppTextStyles.headlineMedium.copyWith(
                          color: c.ink,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        style: AppTextStyles.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroSummary extends StatelessWidget {
  const _HeroSummary({
    required this.snapshot,
    required this.library,
    required this.onShare,
    required this.now,
  });

  final AnalyticsSnapshot snapshot;
  final List<ShelfBook> library;
  final ValueChanged<Rect?> onShare;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final finished = finishedInPeriod(snapshot, library);
    final stats = [
      // A change is only shown against a period that had reading: "up 108
      // on nothing" says nothing.
      (
        'PAGES READ',
        '${snapshot.pagesRead}',
        snapshot.previousPagesRead == 0
            ? 0
            : snapshot.pagesRead - snapshot.previousPagesRead,
      ),
      (
        'SESSIONS',
        '${snapshot.sessions.length}',
        snapshot.previousSessions.isEmpty
            ? 0
            : snapshot.sessions.length - snapshot.previousSessions.length,
      ),
      ('BOOKS FINISHED', '$finished', 0),
      ('AVG SESSION', '${snapshot.averageSessionMinutes} min', 0),
    ];
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _duration(snapshot.readingTime.inMinutes),
                  style: AppTextStyles.editorialTitle.copyWith(
                    color: c.ink,
                    fontSize: 42,
                  ),
                ),
              ),
              Builder(
                builder: (anchor) => IconButton(
                  tooltip: 'Share recap',
                  onPressed: () => onShare(shareOriginOf(anchor)),
                  icon: Icon(AppIcons.share, color: c.primary),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'READING TIME',
                style: AppTextStyles.labelSmall.copyWith(color: c.inkSecondary),
              ),
              _DeltaChip(
                current: snapshot.readingTime.inMinutes,
                previous: snapshot.previousReadingTime.inMinutes,
                period: snapshot.period,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 56,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(
                  _dailyMinutes(snapshot, now),
                  c.primary,
                  strokeWidth: 2.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 520 ? 4 : 2;
              return Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (final stat in stats)
                    SizedBox(
                      width:
                          (constraints.maxWidth -
                              AppSpacing.md * (columns - 1)) /
                          columns,
                      child: _StatCard(
                        label: stat.$1,
                        value: stat.$2,
                        delta: stat.$3,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Icon(
                AppIcons.flameFill,
                color: snapshot.streak.current > 0 ? c.success : c.inkTertiary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${snapshot.streak.current}-day streak · '
                  '${snapshot.streak.longest}-day longest',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.delta,
  });

  final String label;
  final String value;
  final int delta;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md - 2,
      ),
      decoration: BoxDecoration(
        color: c.cardMuted,
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                ),
              ),
              if (delta != 0) ...[
                const SizedBox(width: AppSpacing.xs),
                Text(
                  delta > 0 ? '▲$delta' : '▼${-delta}',
                  semanticsLabel: delta > 0
                      ? '$delta more than the previous period'
                      : '${-delta} fewer than the previous period',
                  style: AppTextStyles.caption.copyWith(
                    color: delta > 0 ? c.success : c.inkTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
          ),
        ],
      ),
    );
  }
}

class _ReadingCharts extends StatelessWidget {
  const _ReadingCharts({required this.snapshot, required this.library});

  final AnalyticsSnapshot snapshot;
  final List<ShelfBook> library;

  @override
  Widget build(BuildContext context) {
    final sessions = snapshot.sessions;
    final buckets = <DateTime, int>{};
    final pages = <DateTime, int>{};
    if (snapshot.period == AnalyticsPeriodView.week ||
        snapshot.period == AnalyticsPeriodView.month) {
      for (
        var day = snapshot.range.from;
        !day.isAfter(snapshot.range.to);
        day = day.add(const Duration(days: 1))
      ) {
        buckets[day] = 0;
        pages[day] = 0;
      }
      for (final session in sessions) {
        final local = session.startedAt.toLocal();
        final day = DateTime(local.year, local.month, local.day);
        buckets[day] = (buckets[day] ?? 0) + session.duration.inMinutes;
        pages[day] = (pages[day] ?? 0) + session.pagesRead;
      }
    } else {
      for (final session in sessions) {
        final local = session.startedAt.toLocal();
        final key = snapshot.period == AnalyticsPeriodView.year
            ? DateTime(local.year, local.month)
            : DateTime(local.year);
        buckets[key] = (buckets[key] ?? 0) + session.duration.inMinutes;
        pages[key] = (pages[key] ?? 0) + session.pagesRead;
      }
    }
    final sortedMinutes = buckets.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final sortedPages = pages.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final byDay = <DateTime, List<ReadingSession>>{};
    for (final session in sessions) {
      final local = session.startedAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      byDay.putIfAbsent(day, () => []).add(session);
    }
    return Column(
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(
                icon: AppIcons.clock,
                title: 'Reading time',
                subtitle: 'Minutes, day by day',
              ),
              const SizedBox(height: AppSpacing.lg),
              _BarChart(
                values: sortedMinutes.map((e) => e.value.toDouble()).toList(),
                labels: [
                  for (final e in sortedMinutes)
                    axisLabelFor(snapshot.period, e.key),
                ],
                semanticLabels: [
                  for (final e in sortedMinutes)
                    spokenLabelFor(snapshot.period, e.key),
                ],
                highlightBest: true,
                onTap: (index) {
                  final date = sortedMinutes[index].key;
                  final daySessions =
                      snapshot.period == AnalyticsPeriodView.week ||
                          snapshot.period == AnalyticsPeriodView.month
                      ? byDay[date] ?? const <ReadingSession>[]
                      : sessions.where((session) {
                          final local = session.startedAt.toLocal();
                          return snapshot.period == AnalyticsPeriodView.year
                              ? local.year == date.year &&
                                    local.month == date.month
                              : local.year == date.year;
                        }).toList();
                  _showSessionSheet(context, date, daySessions, library);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(
                icon: AppIcons.book,
                title: 'Pages per day',
                subtitle: 'The pages you turned',
              ),
              const SizedBox(height: AppSpacing.lg),
              _LineChart(
                values: sortedPages.map((e) => e.value.toDouble()).toList(),
              ),
            ],
          ),
        ),
        if (snapshot.period != AnalyticsPeriodView.week) ...[
          const SizedBox(height: AppSpacing.xl),
          Builder(
            builder: (context) {
              final c = context.c;
              return InkWell(
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                ),
                borderRadius: BorderRadius.circular(AppRadii.lg),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(AppRadii.lg),
                  ),
                  child: Row(
                    children: [
                      Icon(AppIcons.squareGrid2x2, color: c.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Reading activity: ${snapshot.activeDays} active '
                          '${snapshot.activeDays == 1 ? 'day' : 'days'} · View heatmap',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: c.ink,
                          ),
                        ),
                      ),
                      Icon(AppIcons.chevronRight, color: c.inkTertiary),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          _DistributionCard(snapshot: snapshot),
        ],
      ],
    );
  }

  void _showSessionSheet(
    BuildContext context,
    DateTime date,
    List<ReadingSession> sessions,
    List<ShelfBook> library,
  ) {
    final c = context.c;
    unawaited(
      showModalBottomSheet<void>(
        useRootNavigator: true,
        context: context,
        isScrollControlled: true,
        builder: (_) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat.yMMMd().format(date),
                  style: AppTextStyles.titleLarge.copyWith(color: c.ink),
                ),
                const SizedBox(height: AppSpacing.md),
                for (final session in sessions)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: Builder(
                      builder: (context) {
                        final book = library.cast<ShelfBook?>().firstWhere(
                          (item) => item?.id == session.bookId,
                          orElse: () => null,
                        );
                        return Text(
                          '${book?.title ?? 'Book'} · '
                          '${session.duration.inMinutes} min · '
                          '${session.pagesRead} pages',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: c.ink,
                          ),
                        );
                      },
                    ),
                  ),
                if (sessions.isEmpty)
                  Text(
                    'No sessions',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.values,
    required this.labels,
    this.semanticLabels,
    required this.highlightBest,
    required this.onTap,
  });

  final List<double> values;
  final List<String> labels;

  /// Spoken in place of [labels] when given (axis labels may be blank).
  final List<String>? semanticLabels;
  final bool highlightBest;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final peak = values.isEmpty ? 0.0 : values.reduce((a, b) => a > b ? a : b);
    final best = peak == 0 ? -1 : values.indexOf(peak);
    return SizedBox(
      height: 180,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Semantics(
                label:
                    '${(semanticLabels ?? labels)[i]}: '
                    '${values[i].round()} minutes',
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: peak == 0 ? 0 : values[i] / peak),
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic,
                        builder: (_, value, _) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (highlightBest &&
                                i == best &&
                                values.length <= 12)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  _duration(values[i].round()),
                                  maxLines: 1,
                                  textScaler: TextScaler.noScaling,
                                  style: AppTextStyles.caption.copyWith(
                                    color: c.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                            Container(
                              width: values.length > 20 ? 5 : 18,
                              height: math.max(3, value * 120).toDouble(),
                              decoration: BoxDecoration(
                                // Brightest at the top of each bar; the best
                                // bar in full colour, the rest a quieter ramp.
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: highlightBest && i == best
                                      ? [c.chartSecondary, c.primary]
                                      : [
                                          c.primary.withValues(alpha: 0.55),
                                          c.primary.withValues(alpha: 0.22),
                                        ],
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.sm,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        style: AppTextStyles.caption.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LineChart extends StatelessWidget {
  const _LineChart({required this.values});
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      height: 150,
      child: RepaintBoundary(
        // Sized explicitly: in a start-aligned column a bare CustomPaint
        // gets zero width and the chart collapsed to a line at the edge.
        child: CustomPaint(
          size: Size.infinite,
          painter: _LinePainter(values, c.primary),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.values, this.color, {this.strokeWidth = 3});
  final List<double> values;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final max = values.reduce((a, b) => a > b ? a : b);
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? size.width / 2
          : i * size.width / (values.length - 1);
      final y = max == 0
          ? size.height
          : size.height - values[i] / max * size.height;
      points.add(Offset(x, y));
    }
    final fill = Path()..moveTo(points.first.dx, size.height);
    for (final point in points) {
      fill.lineTo(point.dx, point.dy);
    }
    fill.lineTo(points.last.dx, size.height);
    fill.close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      line.cubicTo(
        (previous.dx + current.dx) / 2,
        previous.dy,
        (previous.dx + current.dx) / 2,
        current.dy,
        current.dx,
        current.dy,
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _DistributionCard extends StatelessWidget {
  const _DistributionCard({required this.snapshot});
  final AnalyticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final times = <String, int>{
      'Morning': 0,
      'Afternoon': 0,
      'Evening': 0,
      'Night': 0,
    };
    final weekdays = List<int>.filled(7, 0);
    for (final session in snapshot.sessions) {
      final local = session.startedAt.toLocal();
      final block = local.hour < 6
          ? 'Night'
          : local.hour < 12
          ? 'Morning'
          : local.hour < 17
          ? 'Afternoon'
          : local.hour < 21
          ? 'Evening'
          : 'Night';
      times[block] = (times[block] ?? 0) + session.duration.inMinutes;
      weekdays[local.weekday - 1] += session.duration.inMinutes;
    }
    final peakTime = times.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final peakDay = weekdays.indexOf(weekdays.reduce((a, b) => a > b ? a : b));
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: AppIcons.chartBar,
            title: 'Reading rhythm',
            subtitle: 'When you like to read',
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Time of day',
            style: AppTextStyles.labelMedium.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final entry in times.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  SizedBox(
                    width: 76,
                    child: Text(
                      entry.key,
                      style: AppTextStyles.caption.copyWith(
                        color: entry.key == peakTime.key
                            ? c.primary
                            : c.inkSecondary,
                        fontWeight: entry.key == peakTime.key
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        end: times.values.reduce(math.max) == 0
                            ? 0
                            : entry.value / times.values.reduce(math.max),
                      ),
                      duration: const Duration(milliseconds: 450),
                      builder: (_, value, _) => Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 8,
                          width: math.max(4, value * 160),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: entry.key == peakTime.key
                                  ? [c.primary, c.chartSecondary]
                                  : [
                                      c.primary.withValues(alpha: 0.35),
                                      c.primary.withValues(alpha: 0.2),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    _duration(entry.value),
                    style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Day of week',
            style: AppTextStyles.labelMedium.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 112,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          width: 18,
                          height: weekdays.reduce(math.max) == 0
                              ? 3
                              : math.max(
                                  3,
                                  weekdays[i] / weekdays.reduce(math.max) * 64,
                                ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: i == peakDay
                                  ? [c.chartSecondary, c.primary]
                                  : [
                                      c.primary.withValues(alpha: 0.4),
                                      c.primary.withValues(alpha: 0.18),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i],
                          style: AppTextStyles.caption.copyWith(
                            color: c.inkTertiary,
                          ),
                        ),
                      ],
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

class _HabitsCard extends StatelessWidget {
  const _HabitsCard({required this.snapshot});
  final AnalyticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final goalDays = snapshot.activeDays;
    final consistency = snapshot.consistency;
    final byDay = <String, int>{};
    for (final session in snapshot.sessions) {
      final local = session.startedAt.toLocal();
      final key =
          '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
      byDay[key] = (byDay[key] ?? 0) + session.pagesRead;
    }
    final busiestKey = byDay.isEmpty
        ? null
        : byDay.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    final busiestDate = busiestKey == null ? null : DateTime.parse(busiestKey);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: AppIcons.rosette,
            title: 'Reading habits',
            subtitle: 'Your personal records',
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'PERSONAL RECORDS',
            style: AppTextStyles.labelSmall.copyWith(color: c.inkSecondary),
          ),
          if (busiestDate != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Busiest day',
              style: AppTextStyles.labelMedium.copyWith(color: c.ink),
            ),
            Text(
              DateFormat.MMMd().format(busiestDate),
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 500;
              final children = [
                _HabitTile(
                  label: 'Average session',
                  value: '${snapshot.averageSessionMinutes} min',
                ),
                _HabitTile(
                  label: 'Longest session',
                  value: '${snapshot.longestSessionMinutes} min',
                ),
                _HabitTile(
                  label: 'Reading speed',
                  value: '${snapshot.pagesPerHour} pages/hour',
                ),
              ];
              return wide
                  ? Row(
                      children: [
                        for (final child in children) ...[
                          Expanded(child: child),
                          if (child != children.last)
                            const SizedBox(width: AppSpacing.sm),
                        ],
                      ],
                    )
                  : Column(
                      // Full-width tiles in one even column, rather than
                      // each centred at its own width.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final child in children) ...[
                          child,
                          const SizedBox(height: AppSpacing.sm),
                        ],
                      ],
                    );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              SizedBox(
                width: 88,
                height: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: consistency.clamp(0.0, 1.0),
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        backgroundColor: c.track,
                        color: c.primary,
                      ),
                    ),
                    Text(
                      '${(consistency * 100).round()}%',
                      style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Consistency',
                      style: AppTextStyles.labelMedium.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '$goalDays ${goalDays == 1 ? 'day' : 'days'} read',
                      style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HabitTile extends StatelessWidget {
  const _HabitTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.cardMuted,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppTextStyles.titleMedium.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
          ),
        ],
      ),
    );
  }
}

class _GoalAndBooksCard extends StatelessWidget {
  const _GoalAndBooksCard({
    required this.snapshot,
    required this.allSessions,
    required this.goals,
    required this.library,
    required this.now,
  });

  final AnalyticsSnapshot snapshot;
  final List<ReadingSession> allSessions;
  final Future<List<ReadingGoal>> goals;
  final List<ShelfBook> library;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // The calendar year being looked at. "All" has no year of its own, so it
    // shows this one rather than the 1970 its range starts from.
    final year = snapshot.period == AnalyticsPeriodView.allTime
        ? now.year
        : snapshot.range.from.year;
    // The whole year's sessions under the same rule the Goals screen uses, so
    // the two screens can never disagree about how many books were finished.
    final finished = GoalCoordinator.finishedReadWithin(
      allSessions,
      {
        for (final book in library)
          if (book.isFinished) book.id,
      },
      DateTime(year),
      DateTime(year + 1),
    );
    final isCurrentYear = year == now.year;
    final elapsed = now.difference(DateTime(year)).inDays + 1;
    final daysInYear = DateTime(year + 1).difference(DateTime(year)).inDays;
    final projected = (finished * daysInYear / elapsed).round();
    final genreCounts = <String, int>{};
    for (final book in library) {
      for (final genre in book.genres) {
        genreCounts[genre] = (genreCounts[genre] ?? 0) + 1;
      }
    }
    final bookStats = <({ShelfBook book, int minutes, int pages})>[];
    for (final book in library) {
      final sessions = snapshot.sessions.where(
        (session) => session.bookId == book.id,
      );
      final minutes = sessions.fold(
        0,
        (sum, session) => sum + session.duration.inMinutes,
      );
      final pages = sessions.fold(0, (sum, session) => sum + session.pagesRead);
      if (minutes > 0) {
        bookStats.add((book: book, minutes: minutes, pages: pages));
      }
    }
    bookStats.sort((a, b) => b.minutes.compareTo(a.minutes));
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: AppIcons.flag,
            title: 'Reading goal',
            subtitle: 'How the year is going',
          ),
          const SizedBox(height: AppSpacing.lg),
          FutureBuilder<List<ReadingGoal>>(
            future: goals,
            builder: (context, result) {
              // The reader's own books-per-year goal for this year. With no
              // goal (or an unreadable one) no target is invented: the card
              // reports the count and offers to set one.
              final target = result.data
                  ?.where(
                    (goal) =>
                        goal.type == ReadingGoalType.booksPerYear &&
                        goal.year == year,
                  )
                  .firstOrNull
                  ?.target;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target == null
                        ? '$finished ${finished == 1 ? 'book' : 'books'} '
                              'finished in $year'
                        : '$finished / $target books in $year',
                    style: AppTextStyles.titleLarge.copyWith(color: c.ink),
                  ),
                  if (target != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      child: LinearProgressIndicator(
                        value: (finished / target).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: c.track,
                        color: c.primary,
                      ),
                    ),
                  ],
                  if (isCurrentYear) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'At this pace you’ll finish about $projected '
                      '${projected == 1 ? 'book' : 'books'} this year.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ],
                  if (target == null &&
                      result.connectionState == ConnectionState.done) ...[
                    const SizedBox(height: AppSpacing.xs),
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, AppSpacing.minTap),
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const GoalsScreen()),
                      ),
                      child: Text(
                        'Set a yearly goal',
                        style: AppTextStyles.bodyLarge.copyWith(
                          color: c.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          if (genreCounts.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            Text(
              'TOP GENRES',
              style: AppTextStyles.titleMedium.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.md),
            GenreDonutChart(genres: genreCounts),
          ],
          if (bookStats.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            Text(
              'BOOK LENGTHS',
              style: AppTextStyles.titleMedium.copyWith(color: c.ink),
            ),
            Text(
              'PER BOOK',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
            const SizedBox(height: AppSpacing.md),
            for (final item in bookStats.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      height: 48,
                      child: BookCoverWidget(
                        book: item.book.book,
                        width: 32,
                        height: 48,
                        borderRadius: AppRadii.xs,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.labelLarge.copyWith(
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final peak = bookStats
                                  .take(5)
                                  .map((b) => b.minutes)
                                  .fold(1, math.max);
                              return Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Container(
                                  height: 6,
                                  width: math.max(
                                    6,
                                    constraints.maxWidth * item.minutes / peak,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [c.primary, c.chartSecondary],
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.pill,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${item.pages} pages · ${_duration(item.minutes)}',
                            style: AppTextStyles.caption.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SpendingSection extends StatefulWidget {
  const _SpendingSection({
    required this.library,
    required this.snapshot,
    required this.onSourceSelected,
  });

  final List<ShelfBook> library;
  final AnalyticsSnapshot snapshot;
  final ValueChanged<String> onSourceSelected;

  @override
  State<_SpendingSection> createState() => _SpendingSectionState();
}

class _SpendingSectionState extends State<_SpendingSection> {
  BookSpendingPeriod _period = BookSpendingPeriod.year;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = widget.snapshot.range.to;
    final summary = BookSourceSelector.summarize(
      books: widget.library,
      period: _period,
      nowLocal: now,
    );
    final hasPrices =
        summary.periodSpentByCurrency.isNotEmpty ||
        (summary.totalSpentByCurrency.isNotEmpty);
    final periodMap = _period == BookSpendingPeriod.year
        ? summary.periodSpentByCurrency
        : summary.periodSpentByCurrency;
    final paidCount = _period == BookSpendingPeriod.year
        ? summary.periodPaidBooks
        : summary.periodPaidBooks;
    final hours = widget.snapshot.readingTime.inMinutes / 60;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: AppIcons.tray,
            title: 'Book spending',
            subtitle: 'What your library costs',
          ),
          const SizedBox(height: AppSpacing.md),
          // The app's own segmented control: short labels that fit, and it
          // falls back to wrapping pills rather than squeezing them.
          ShelfSegmented<BookSpendingPeriod>(
            values: const [BookSpendingPeriod.month, BookSpendingPeriod.year],
            selected: _period,
            labelOf: (period) =>
                period == BookSpendingPeriod.month ? 'This month' : 'This year',
            onChanged: (value) {
              Haptics.selection();
              setState(() => _period = value);
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!hasPrices)
            Text(
              'Add where you got your books to see what your library costs.',
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            )
          else ...[
            Text(
              _formatSpent(periodMap),
              style: AppTextStyles.editorialTitle.copyWith(
                color: c.ink,
                fontSize: 34,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '$paidCount paid ${paidCount == 1 ? 'book' : 'books'}',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
            if (hours >= 1) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Cost per hour read · '
                '${_formatSpent({for (final entry in periodMap.entries) entry.key: entry.value / hours})}',
                style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            for (final source in summary.sources)
              if ((summary.sourceCounts[source] ?? 0) > 0)
                InkWell(
                  onTap: () => widget.onSourceSelected(source),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.divider)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            source,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: c.ink,
                            ),
                          ),
                        ),
                        Text(
                          '${summary.sourceCounts[source]} '
                          '${summary.sourceCounts[source] == 1 ? 'book' : 'books'}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          AppIcons.chevronRight,
                          size: 18,
                          color: c.inkTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  String _formatSpent(Map<String, double> amounts) {
    if (amounts.isEmpty) return '0';
    final parts = <String>[];
    for (final entry in amounts.entries) {
      parts.add(
        NumberFormat.simpleCurrency(name: entry.key).format(entry.value),
      );
    }
    return parts.join(' / ');
  }
}

/// What the numbers add up to: a grid of short, specific findings, each with
/// the figure that backs it. Only claims the data supports are made — every
/// tile needs a minimum sample, so a single session never "reveals a habit".
class _InsightsCard extends StatelessWidget {
  const _InsightsCard({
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
    final c = context.c;
    final insights = <_Insight>[];
    final sessions = snapshot.sessions;
    if (sessions.length >= 5 && snapshot.activeDays >= 3) {
      final weekend = sessions
          .where((session) {
            final weekday = session.startedAt.toLocal().weekday;
            return weekday == DateTime.saturday || weekday == DateTime.sunday;
          })
          .fold(0, (sum, session) => sum + session.duration.inMinutes);
      final weekdays = sessions
          .where((session) {
            final weekday = session.startedAt.toLocal().weekday;
            return weekday >= DateTime.monday && weekday <= DateTime.friday;
          })
          .fold(0, (sum, session) => sum + session.duration.inMinutes);
      if (weekend > 0 && weekdays > 0) {
        // Per day, not in total: there are five weekdays and two weekend days.
        final perWeekend = weekend / 2;
        final perWeekday = weekdays / 5;
        final change = ((perWeekend - perWeekday) / perWeekday * 100)
            .round()
            .abs();
        insights.add(
          _Insight(
            AppIcons.calendar,
            '$change%',
            perWeekend >= perWeekday
                ? 'more per day on weekends'
                : 'more per day on weekdays',
          ),
        );
      }
      if (snapshot.mostActiveHour != null) {
        final hour = snapshot.mostActiveHour!;
        insights.add(
          _Insight(
            AppIcons.clock,
            DateFormat.j().format(DateTime(2026, 1, 1, hour)),
            'is when you read most',
          ),
        );
      }
    }
    if (snapshot.streak.longest > 1) {
      insights.add(
        _Insight(
          AppIcons.flameFill,
          '${snapshot.streak.longest} days',
          'your longest streak',
        ),
      );
    }
    if (snapshot.pagesPerHour > 0 && snapshot.readingTime.inMinutes >= 30) {
      insights.add(
        _Insight(
          AppIcons.speedometer,
          '${snapshot.pagesPerHour} pages',
          'an hour, on average',
        ),
      );
    }

    // Forecasts, from the reader's own pace across all their history.
    final pace = _pagesPerMinute(allSessions);
    final current = library.where((b) => b.isReading).toList()
      ..sort((a, b) => b.currentPage.compareTo(a.currentPage));
    for (final book in current) {
      final total = book.totalPages ?? 0;
      final left = total - book.currentPage;
      if (pace == null || total <= 0 || left <= 0) continue;
      final recentDays = _recentDailyMinutes(allSessions, now);
      if (recentDays <= 0) break;
      final days = (left / pace / recentDays).ceil();
      final date = DateTime(now.year, now.month, now.day + days);
      insights.add(
        _Insight(
          AppIcons.flag,
          DateFormat.MMMd().format(date),
          'to finish ${book.title} at your recent pace',
        ),
      );
      break;
    }
    if (insights.isEmpty) {
      return _Card(
        child: Text(
          'Insights unlock after a few more sessions.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: const _SectionTitle(
            icon: AppIcons.sparkles,
            title: 'Insights',
            subtitle: 'What your reading says about you',
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final large = MediaQuery.textScalerOf(context).scale(10) > 13;
            final columns = large ? 1 : 2;
            const gap = AppSpacing.sm;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final insight in insights)
                  SizedBox(width: width, child: _InsightTile(insight)),
              ],
            );
          },
        ),
      ],
    );
  }

  static double? _pagesPerMinute(List<ReadingSession> sessions) {
    final pages = sessions.fold(0, (sum, s) => sum + s.pagesRead);
    final minutes = sessions.fold(0, (sum, s) => sum + s.duration.inMinutes);
    if (pages < 20 || minutes < 30) return null;
    return pages / minutes;
  }

  /// Average minutes a day over the last two weeks.
  static double _recentDailyMinutes(
    List<ReadingSession> sessions,
    DateTime now,
  ) {
    final from = now.subtract(const Duration(days: 14));
    final minutes = sessions
        .where((s) => s.startedAt.toLocal().isAfter(from))
        .fold(0, (sum, s) => sum + s.duration.inMinutes);
    return minutes / 14;
  }
}

class _Insight {
  const _Insight(this.icon, this.value, this.caption);
  final IconData icon;
  final String value;
  final String caption;
}

class _InsightTile extends StatelessWidget {
  const _InsightTile(this.insight);
  final _Insight insight;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: '${insight.value} ${insight.caption}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm - 2),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.chartSecondary, c.primary],
                ),
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Icon(insight.icon, size: 16, color: c.onPrimary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              insight.value,
              style: AppTextStyles.headlineMedium.copyWith(
                color: c.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              insight.caption,
              style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// "▲ 18% vs last month": reading time against the period before, in words
/// as well as colour.
class _DeltaChip extends StatelessWidget {
  const _DeltaChip({
    required this.current,
    required this.previous,
    required this.period,
  });
  final int current;
  final int previous;
  final AnalyticsPeriodView period;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (previous <= 0 || period == AnalyticsPeriodView.allTime) {
      return const SizedBox.shrink();
    }
    final change = ((current - previous) / previous * 100).round();
    final up = change >= 0;
    final label = switch (period) {
      AnalyticsPeriodView.week => 'last week',
      AnalyticsPeriodView.month => 'last month',
      AnalyticsPeriodView.year => 'last year',
      AnalyticsPeriodView.allTime => '',
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: up ? c.finishedTagBg : c.cardMuted,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        '${up ? '▲' : '▼'} ${change.abs()}% vs $label',
        semanticsLabel:
            '${change.abs()} percent ${up ? 'more' : 'less'} than $label',
        style: AppTextStyles.caption.copyWith(
          color: up ? c.finishedTag : c.inkSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Minutes per day across the snapshot's range, up to today, for the hero
/// sparkline. Days still to come are not drawn as zeros.
List<double> _dailyMinutes(AnalyticsSnapshot snapshot, DateTime now) {
  final from = snapshot.range.from;
  final today = DateTime(now.year, now.month, now.day);
  final to = snapshot.range.to.isAfter(today) ? today : snapshot.range.to;
  final days = to.difference(from).inDays + 1;
  if (days <= 0 || days > 400) {
    // All time: one point per month with reading.
    final months = <DateTime, double>{};
    for (final s in snapshot.sessions) {
      final l = s.startedAt.toLocal();
      final key = DateTime(l.year, l.month);
      months[key] = (months[key] ?? 0) + s.duration.inMinutes;
    }
    final keys = months.keys.toList()..sort();
    return [for (final k in keys) months[k]!];
  }
  final values = List<double>.filled(days, 0);
  for (final s in snapshot.sessions) {
    final l = s.startedAt.toLocal();
    final index = DateTime(l.year, l.month, l.day).difference(from).inDays;
    if (index >= 0 && index < days) values[index] += s.duration.inMinutes;
  }
  return values;
}

/// A section's heading: a small gradient badge with its icon, a bold title
/// and one line saying what the section answers.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      header: true,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [c.chartSecondary, c.primary],
              ),
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Icon(icon, size: 18, color: c.onPrimary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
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
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: child,
    );
  }
}

String _duration(int minutes) {
  if (minutes <= 0) return '0m';
  final hours = minutes ~/ 60;
  final remainder = minutes % 60;
  if (hours == 0) return '${remainder}m';
  if (remainder == 0) return '${hours}h';
  return '${hours}h ${remainder}m';
}

/// Finished books attributed to the snapshot's period: finished books with
/// reading activity inside it. The shelf stores status, not a finish date, so
/// this is the strongest claim the data supports — and it is the same rule
/// goals use, so every "finished" figure on screen agrees.
@visibleForTesting
int finishedInPeriod(AnalyticsSnapshot snapshot, List<ShelfBook> library) {
  final active = {for (final session in snapshot.sessions) session.bookId};
  return library
      .where((book) => book.isFinished && active.contains(book.id))
      .length;
}
