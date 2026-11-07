import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_activity.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../session_display.dart';
import '../widgets/session_editor_form.dart';
import '../widgets/session_history_list.dart';

/// Cross-library reading history, newest first.
///
/// Reached from the Profile screen. Every row is a persisted session read from
/// SQLite on demand; when there is no history it says so rather than showing
/// sample rows.
///
/// Add, edit and delete are all here, on the *historical* sessions only. The
/// session currently running has no row and is not listed, so it cannot be
/// edited or removed from here — it is ended from the book it belongs to.
class ReadingHistoryScreen extends StatefulWidget {
  const ReadingHistoryScreen({super.key});

  @override
  State<ReadingHistoryScreen> createState() => _ReadingHistoryScreenState();
}

class _ReadingHistoryScreenState extends State<ReadingHistoryScreen> {
  /// How many sessions the list itself renders. The *totals* come from a
  /// separate aggregate query, so a long history is summarised honestly
  /// instead of quietly becoming "the last 200".
  static const _listLimit = 200;

  late Future<List<ReadingSession>> _history;

  /// Real all-time totals, read alongside the list. `null` means the totals
  /// could not be read — which must not be shown as a confident zero.
  late Future<SessionTotals?> _totals;

  /// Bumped after any add/edit/delete so the list reloads. Simpler and more
  /// honest than trying to splice a future in: the repository is the source of
  /// truth and a fresh read cannot disagree with it.
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _history = _load();
    _totals = _loadTotals();
  }

  Future<List<ReadingSession>> _load() =>
      ShelfScope.read(context).recentHistory(limit: _listLimit);

  Future<SessionTotals?> _loadTotals() =>
      ShelfScope.read(context).readingTotals();

  void _reload() => setState(() {
    _revision++;
    _history = _load();
    _totals = _loadTotals();
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    final canAdd = shelf.sessionsSupported && shelf.bookCount > 0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    tooltip: 'Back',
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Reading History',
                      style: AppTextStyles.headlineLarge.copyWith(
                        fontSize: 22,
                        color: c.ink,
                      ),
                    ),
                  ),
                  if (canAdd)
                    IconButton(
                      onPressed: _openAddSheet,
                      icon: const Icon(Icons.add),
                      tooltip: 'Add a past reading session',
                    ),
                ],
              ),
            ),
            Expanded(
              // Keyed on the revision so a delete/edit rebuilds even when the
              // future resolves synchronously from the in-memory mock.
              child: FutureBuilder<List<ReadingSession>>(
                key: ValueKey(_revision),
                future: _history,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return LoadFailure(
                      message: 'Your reading history could not be loaded.',
                      onRetry: _reload,
                    );
                  }
                  final sessions = snapshot.data ?? const <ReadingSession>[];
                  if (sessions.isEmpty) {
                    return ShelfContentFrame(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.screenPadding,
                        ),
                        child: EmptyReadingHistory(
                          message: shelf.bookCount == 0
                              ? 'Add a book, start reading, and your sessions '
                                    'will appear here.'
                              : 'No reading sessions yet. Start one from a book '
                                    'you are reading, or add a past session.',
                        ),
                      ),
                    );
                  }
                  return RefreshIndicator(
                    // Awaited so the spinner stays up until the query has
                    // actually resolved; `async => _reload()` returns void and
                    // dismisses immediately.
                    onRefresh: () async {
                      _reload();
                      await Future<void>.delayed(
                        const Duration(milliseconds: 300),
                      );
                    },
                    child: ShelfContentFrame(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenPadding,
                          AppSpacing.xl,
                          AppSpacing.screenPadding,
                          AppSpacing.xxxl,
                        ),
                        children: [
                          FutureBuilder<SessionTotals?>(
                            future: _totals,
                            builder: (context, totalsSnapshot) {
                              final totals = totalsSnapshot.data;
                              return _HistorySummary(
                                totals: totals,
                                failed:
                                    totalsSnapshot.connectionState ==
                                        ConnectionState.done &&
                                    totals == null,
                                listedSessions: sessions.length,
                                hasMore:
                                    (totals?.sessionCount ?? sessions.length) >
                                    _listLimit,
                              );
                            },
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          SessionHistoryList(
                            sessions: sessions,
                            showBook: true,
                            onEdit: _openEditSheet,
                            onDelete: _confirmDelete,
                          ),
                          if (sessions.length >= _listLimit)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.lg,
                              ),
                              child: Text(
                                'Showing the most recent $_listLimit sessions.',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.caption.copyWith(
                                  color: c.inkTertiary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The books a session can be attributed to, as (id, title) pairs.
  List<({String id, String title})> get _bookChoices {
    final shelf = ShelfScope.read(context);
    return [
      for (final book in shelf.allBooks) (id: book.id, title: book.title),
    ];
  }

  Future<void> _openAddSheet() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        // The form's own column overflows a short screen once the keyboard
        // claims ~300dp; SafeArea keeps it clear of the home indicator too.
        child: SafeArea(
          top: false,
          child: SessionEditorForm(
            books: _bookChoices,
            nowLocal: ShelfScope.read(context).nowLocal,
            onSubmit:
                ({
                  required bookId,
                  required startTime,
                  required endTime,
                  required startPage,
                  required endPage,
                }) async {
                  final shelf = ShelfScope.read(context);
                  final ok = await shelf.addSession(
                    bookId: bookId,
                    startTime: startTime,
                    endTime: endTime,
                    startPage: startPage,
                    endPage: endPage,
                  );
                  if (!ok) return shelf.lastFailureMessage;
                  if (!mounted) return null;
                  Navigator.pop(context, true);
                  return null;
                },
          ),
        ),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _openEditSheet(ReadingSession session) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        // The form's own column overflows a short screen once the keyboard
        // claims ~300dp; SafeArea keeps it clear of the home indicator too.
        child: SafeArea(
          top: false,
          child: SessionEditorForm(
            session: session,
            books: _bookChoices,
            nowLocal: ShelfScope.read(context).nowLocal,
            onSubmit:
                ({
                  required startTime,
                  required endTime,
                  required startPage,
                  required endPage,
                  required bookId,
                }) async {
                  final shelf = ShelfScope.read(context);
                  final ok = await shelf.updateSession(
                    id: session.id,
                    startTime: startTime,
                    endTime: endTime,
                    startPage: startPage,
                    endPage: endPage,
                  );
                  if (!ok) return shelf.lastFailureMessage;
                  if (!mounted) return null;
                  Navigator.pop(context, true);
                  return null;
                },
          ),
        ),
      ),
    );
    if (saved == true) _reload();
  }

  /// Deleting is destructive and changes every derived statistic, so it is
  /// always confirmed, and the dialog names the exact session being removed.
  Future<void> _confirmDelete(ReadingSession session) async {
    final c = context.c;
    final shelf = ShelfScope.read(context);
    final bookTitle = shelf.bookById(session.bookId)?.title ?? 'this book';
    final day = formatSessionDay(session.startedAt.toLocal());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this session?'),
        content: Text(
          '$bookTitle on $day — '
          '${formatSessionPages(session.pagesRead)} in '
          '${formatSessionDuration(session.duration)}.\n\n'
          'Deleting it updates your history, analytics, streak and goals. '
          'This cannot be undone.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: c.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final ok = await shelf.deleteSession(session.id);
    if (!mounted) return;
    _reload();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Session deleted'
              : shelf.lastFailureMessage ?? 'The session could not be deleted.',
        ),
      ),
    );
  }
}

/// All-time totals for the reader's reading history.
///
/// Fed by a `COUNT`/`SUM` over storage ([SessionTotals]) rather than by summing
/// the visible page, so the figures stay correct no matter how many sessions
/// exist. The card says so explicitly when older sessions exist but are not on
/// screen — a summary that quietly means "the last 200" is exactly the kind of
/// number that looks right and is not.
class _HistorySummary extends StatelessWidget {
  /// Real totals, or `null` while the aggregate query is still running.
  final SessionTotals? totals;

  /// True when the totals finished loading but could not be read. Shown as an
  /// explicit failure, never as "0".
  final bool failed;

  /// How many sessions the list below actually rendered.
  final int listedSessions;

  /// Whether the list is capped and therefore incomplete.
  final bool hasMore;

  const _HistorySummary({
    required this.totals,
    required this.failed,
    required this.listedSessions,
    required this.hasMore,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final minutes = totals?.readingDuration.inMinutes;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (failed)
            Semantics(
              liveRegion: true,
              child: Text(
                'Your reading totals could not be read. Pull down to try again.',
                style: AppTextStyles.bodySmall.copyWith(color: c.danger),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 480 ? 3 : 2;
                final gap = AppSpacing.md;
                final width =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                final items = [
                  (
                    totals == null ? '…' : '${totals!.sessionCount}',
                    'SESSIONS',
                  ),
                  (totals == null ? '…' : '${totals!.pagesRead}', 'PAGES'),
                  (
                    minutes == null
                        ? '…'
                        : minutes < 60
                        ? '${minutes}m'
                        : '${(minutes / 60).toStringAsFixed(1)}h',
                    'TIME',
                  ),
                ];
                return Wrap(
                  spacing: gap,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final item in items)
                      SizedBox(
                        width: width,
                        child: _SummaryItem(value: item.$1, label: item.$2),
                      ),
                  ],
                );
              },
            ),
          if (hasMore) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              label: totals == null
                  ? 'Not every session is shown.'
                  : 'Showing $listedSessions of ${totals!.sessionCount} '
                        'sessions below.',
              child: ExcludeSemantics(
                child: Text(
                  totals == null
                      ? 'Not every session is shown below.'
                      : 'All-time totals. Showing $listedSessions of '
                            '${totals!.sessionCount} sessions below.',
                  style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String value;
  final String label;

  const _SummaryItem({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: AppTextStyles.headlineMedium.copyWith(color: c.ink)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(color: c.inkTertiary),
        ),
      ],
    );
  }
}
