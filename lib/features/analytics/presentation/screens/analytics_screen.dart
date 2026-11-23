import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/analytics_selector.dart';
import '../../../../domain/services/book_source_selector.dart';
import '../../../session/presentation/screens/reading_history_screen.dart';
import '../../../session/presentation/screens/reading_session_screen.dart';
import '../../../shelf/presentation/screens/shelf_screen.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../profile/presentation/screens/profile_screen.dart';
import '../widgets/genre_donut_chart.dart';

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

  Future<List<ReadingSession>> _sessions(ShelfState shelf) =>
      shelf.allSessions();

  void _selectPeriod(AnalyticsPeriodView period) {
    HapticFeedback.selectionClick();
    setState(() {
      _period = period;
      _offset = 0;
    });
  }

  void _movePeriod(int delta) {
    if (_period == AnalyticsPeriodView.allTime) return;
    HapticFeedback.selectionClick();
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
    var book = active == null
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
    await FilePicker.platform.saveFile(
      dialogTitle: 'Export Shelf analytics',
      fileName:
          'shelf-analytics-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv',
      type: FileType.custom,
      allowedExtensions: const ['csv'],
      bytes: Uint8List.fromList(csv.codeUnits),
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
    final shelf = ShelfScope.of(context);
    final c = context.c;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: FutureBuilder<List<ReadingSession>>(
          future: _sessions(shelf),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Your analytics could not be loaded.',
                  style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                ),
              );
            }
            final sessions = snapshot.data ?? const [];
            final snapshotData = AnalyticsSelector.compute(
              sessions: sessions,
              library: shelf.allBooks,
              period: _period,
              now: shelf.nowLocal,
              offset: _offset,
            );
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
                              PopupMenuButton<String>(
                                tooltip: 'Analytics menu',
                                icon: Icon(
                                  Icons.more_horiz,
                                  color: c.inkSecondary,
                                ),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'export',
                                    child: Text('Export data'),
                                  ),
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
                            Screenshot(
                              controller: _shareCapture,
                              child: _ShareRecapCard(
                                snapshot: snapshotData,
                                library: shelf.allBooks,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            _HeroSummary(
                              snapshot: snapshotData,
                              library: shelf.allBooks,
                              onShare: () => _shareRecap(),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _ReadingCharts(
                              snapshot: snapshotData,
                              library: shelf.allBooks,
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _HabitsCard(snapshot: snapshotData),
                            const SizedBox(height: AppSpacing.xl),
                            _GoalAndBooksCard(
                              snapshot: snapshotData,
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
                            const SizedBox(height: AppSpacing.xl),
                            _InsightsCard(snapshot: snapshotData),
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

  Future<void> _shareRecap() async {
    final bytes = await _shareCapture.capture(pixelRatio: 3);
    if (bytes == null) return;
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/shelf-analytics-recap.png');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: 'My Shelf reading recap'),
    );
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
    final c = context.c;
    return LayoutBuilder(
      builder: (context, constraints) {
        final options = AnalyticsPeriodView.values;
        return Container(
          height: 48,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: c.cardMuted,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: LayoutBuilder(
            builder: (context, inner) {
              final width = (inner.maxWidth - 8) / options.length;
              final selected = options.indexOf(period);
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    left: selected * width,
                    top: 0,
                    bottom: 0,
                    width: width,
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(color: c.border),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final option in options)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: option == period,
                            child: InkWell(
                              onTap: () => onSelect(option),
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                              child: Center(
                                child: Text(
                                  switch (option) {
                                    AnalyticsPeriodView.week => 'Week',
                                    AnalyticsPeriodView.month => 'Month',
                                    AnalyticsPeriodView.year => 'Year',
                                    AnalyticsPeriodView.allTime => 'All',
                                  },
                                  style: AppTextStyles.labelMedium.copyWith(
                                    color: option == period
                                        ? c.ink
                                        : c.inkSecondary,
                                    fontSize: 14,
                                    fontWeight: option == period
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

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
    String range;
    if (snapshot.period == AnalyticsPeriodView.allTime) {
      range =
          '${DateFormat.yMMMd().format(snapshot.range.from)} – '
          '${DateFormat.yMMMd().format(snapshot.range.to)}';
    } else if (snapshot.period == AnalyticsPeriodView.year) {
      range = '${snapshot.range.from.year}';
    } else if (snapshot.period == AnalyticsPeriodView.month) {
      range = DateFormat.yMMMM().format(snapshot.range.from);
    } else {
      range =
          '${DateFormat.MMMd().format(snapshot.range.from)} – '
          '${DateFormat.MMMd().format(snapshot.range.to)}';
    }
    return Row(
      children: [
        if (snapshot.period != AnalyticsPeriodView.allTime)
          IconButton(
            tooltip: snapshot.period == AnalyticsPeriodView.month
                ? 'Previous month'
                : 'Previous period',
            onPressed: onPrevious,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.chevron_left),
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
            icon: const Icon(Icons.chevron_right),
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
            child: Icon(Icons.show_chart_rounded, color: c.primary, size: 32),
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

class _ShareRecapCard extends StatelessWidget {
  const _ShareRecapCard({required this.snapshot, required this.library});

  final AnalyticsSnapshot snapshot;
  final List<ShelfBook> library;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final pages = snapshot.pagesRead;
    final books = library.where((book) => book.isFinished).length;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Shelf recap',
            style: AppTextStyles.labelMedium.copyWith(
              color: c.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _duration(snapshot.readingTime.inMinutes),
            style: AppTextStyles.editorialTitle.copyWith(
              color: c.onPrimaryContainer,
              fontSize: 38,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '$pages pages · ${snapshot.sessions.length} sessions · '
            '$books finished · ${snapshot.streak.current}-day streak',
            style: AppTextStyles.bodySmall.copyWith(
              color: c.onPrimaryContainer,
            ),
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
  });

  final AnalyticsSnapshot snapshot;
  final List<ShelfBook> library;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final finishedIds = snapshot.sessions
        .map((session) => session.bookId)
        .toSet();
    final finished = library
        .where((book) => book.isFinished && finishedIds.contains(book.id))
        .length;
    final stats = [
      (
        'PAGES READ',
        '${snapshot.pagesRead}',
        snapshot.pagesRead - snapshot.previousPagesRead,
      ),
      (
        'SESSIONS',
        '${snapshot.sessions.length}',
        snapshot.sessions.length - snapshot.previousSessions.length,
      ),
      ('BOOKS FINISHED', '$finished', finished),
      (
        'Avg session',
        '${snapshot.averageSessionMinutes} min',
        snapshot.averageSessionMinutes,
      ),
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
              IconButton(
                tooltip: 'Share recap',
                onPressed: onShare,
                icon: Icon(Icons.share_outlined, color: c.primary),
              ),
            ],
          ),
          Text(
            'READING TIME',
            style: AppTextStyles.labelSmall.copyWith(color: c.inkSecondary),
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
                Icons.local_fire_department_rounded,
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
      constraints: const BoxConstraints(minHeight: 92),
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
            style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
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
    final c = context.c;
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
              Text(
                'Reading time',
                style: AppTextStyles.titleMedium.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.lg),
              _BarChart(
                values: sortedMinutes.map((e) => e.value.toDouble()).toList(),
                labels: sortedMinutes.map((e) {
                  if (snapshot.period == AnalyticsPeriodView.week ||
                      snapshot.period == AnalyticsPeriodView.month) {
                    return DateFormat.E().format(e.key);
                  }
                  return snapshot.period == AnalyticsPeriodView.year
                      ? DateFormat.MMMM().format(e.key).substring(0, 3)
                      : '${e.key.year}';
                }).toList(),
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
              Text(
                'Pages per day',
                style: AppTextStyles.titleMedium.copyWith(color: c.ink),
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
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.grid_view_rounded, color: c.primary),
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
                      Icon(Icons.chevron_right, color: c.inkTertiary),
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
    showModalBottomSheet<void>(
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
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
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
                        style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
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
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.values,
    required this.labels,
    required this.highlightBest,
    required this.onTap,
  });

  final List<double> values;
  final List<String> labels;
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
                label: '${labels[i]}: ${values[i].round()} minutes',
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: peak == 0 ? 0 : values[i] / peak),
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic,
                        builder: (_, value, _) => Container(
                          width: values.length > 20 ? 5 : 18,
                          height: math.max(3, value * 130).toDouble(),
                          decoration: BoxDecoration(
                            color: highlightBest && i == best
                                ? c.primary
                                : c.primary.withValues(alpha: 0.42),
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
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
      child: CustomPaint(painter: _LinePainter(values, c.primary)),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.values, this.color);
  final List<double> values;
  final Color color;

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
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.12));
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
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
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
          Text(
            'Reading rhythm',
            style: AppTextStyles.titleMedium.copyWith(color: c.ink),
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
                            color: entry.key == peakTime.key
                                ? c.primary
                                : c.track,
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
                            color: i == peakDay ? c.primary : c.track,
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
          Text(
            'Reading habits',
            style: AppTextStyles.titleMedium.copyWith(color: c.ink),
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
                    CircularProgressIndicator(
                      value: consistency.clamp(0.0, 1.0),
                      strokeWidth: 8,
                      backgroundColor: c.track,
                      color: c.primary,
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
    required this.library,
    required this.now,
  });

  final AnalyticsSnapshot snapshot;
  final List<ShelfBook> library;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final year = snapshot.range.from.year;
    final finishedIds = snapshot.sessions
        .map((session) => session.bookId)
        .toSet();
    final finished = library
        .where((book) => book.isFinished && finishedIds.contains(book.id))
        .length;
    final elapsed = year == now.year
        ? now.difference(DateTime(year)).inDays + 1
        : DateTime(year + 1).difference(DateTime(year)).inDays;
    final daysInYear = DateTime(year + 1).difference(DateTime(year)).inDays;
    final target = 12;
    final projected = elapsed == 0
        ? finished
        : (finished * daysInYear / elapsed).round();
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
          Text(
            'Reading goal',
            style: AppTextStyles.titleMedium.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            '$finished / $target books in $year',
            style: AppTextStyles.titleLarge.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: LinearProgressIndicator(
              value: target == 0 ? 0 : (finished / target).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: c.track,
              color: c.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'At this pace you’ll finish about $projected books this year.',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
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
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmall.copyWith(color: c.ink),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '${item.pages} pages · ${_duration(item.minutes)}',
                        textAlign: TextAlign.end,
                        style: AppTextStyles.caption.copyWith(
                          color: c.inkSecondary,
                        ),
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
          Text(
            'Book spending',
            style: AppTextStyles.titleMedium.copyWith(color: c.ink),
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<BookSpendingPeriod>(
            segments: const [
              ButtonSegment(
                value: BookSpendingPeriod.month,
                label: Text('Month spending'),
              ),
              ButtonSegment(
                value: BookSpendingPeriod.year,
                label: Text('Year spending'),
              ),
            ],
            selected: {_period},
            onSelectionChanged: (value) {
              HapticFeedback.selectionClick();
              setState(() => _period = value.first);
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
                          Icons.chevron_right,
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

class _InsightsCard extends StatelessWidget {
  const _InsightsCard({required this.snapshot});
  final AnalyticsSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final insights = <String>[];
    if (snapshot.sessions.length >= 5 && snapshot.activeDays >= 3) {
      final weekend = snapshot.sessions
          .where((session) {
            final weekday = session.startedAt.toLocal().weekday;
            return weekday == DateTime.saturday || weekday == DateTime.sunday;
          })
          .fold(0, (sum, session) => sum + session.duration.inMinutes);
      final weekdays = snapshot.sessions
          .where((session) {
            final weekday = session.startedAt.toLocal().weekday;
            return weekday >= DateTime.monday && weekday <= DateTime.friday;
          })
          .fold(0, (sum, session) => sum + session.duration.inMinutes);
      if (weekend > 0 && weekdays > 0) {
        final change = ((weekend - weekdays) / weekdays * 100).round().abs();
        insights.add(
          weekend >= weekdays
              ? 'You read $change% more on weekends.'
              : 'You read $change% more on weekdays.',
        );
      }

      if (snapshot.streak.longest > 0) {
        insights.add('Your longest streak is ${snapshot.streak.longest} days.');
      }
      if (snapshot.mostActiveHour != null) {
        final hour = snapshot.mostActiveHour!;
        final label = DateFormat.jm().format(DateTime(2026, 1, 1, hour));
        insights.add('You read most around $label.');
      }
    }
    if (insights.isEmpty) {
      return _Card(
        child: Text(
          'Insights unlock after a few more sessions.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
      );
    }
    return SizedBox(
      height: 150,
      child: PageView(
        children: [
          for (final insight in insights.take(3))
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _Card(
                child: Text(
                  insight,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
        border: Border.all(color: c.border),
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
