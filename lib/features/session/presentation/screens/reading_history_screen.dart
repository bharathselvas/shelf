import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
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
  late Future<List<ReadingSession>> _history;

  /// Bumped after any add/edit/delete so the list reloads. Simpler and more
  /// honest than trying to splice a future in: the repository is the source of
  /// truth and a fresh read cannot disagree with it.
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _history = _load();
  }

  Future<List<ReadingSession>> _load() =>
      ShelfScope.read(context).recentHistory(limit: 200);

  void _reload() => setState(() {
    _revision++;
    _history = _load();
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
                    return _HistoryError(
                      message: 'Your reading history could not be loaded.',
                      onRetry: _reload,
                    );
                  }
                  final sessions = snapshot.data ?? const <ReadingSession>[];
                  if (sessions.isEmpty) {
                    return SingleChildScrollView(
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
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => _reload(),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenPadding,
                        AppSpacing.xl,
                        AppSpacing.screenPadding,
                        AppSpacing.xxxl,
                      ),
                      children: [
                        _HistorySummary(sessions: sessions),
                        const SizedBox(height: AppSpacing.xl),
                        SessionHistoryList(
                          sessions: sessions,
                          showBook: true,
                          onEdit: _openEditSheet,
                          onDelete: _confirmDelete,
                        ),
                      ],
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
        child: SessionEditorForm(
          books: _bookChoices,
          nowLocal: ShelfScope.read(context).nowLocal,
          onSubmit: ({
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
            if (!ok) return;
            if (!mounted) return;
            Navigator.pop(context, true);
          },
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
        child: SessionEditorForm(
          session: session,
          books: _bookChoices,
          nowLocal: ShelfScope.read(context).nowLocal,
          onSubmit: ({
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
            if (!ok) return;
            if (!mounted) return;
            Navigator.pop(context, true);
          },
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
          ok ? 'Session deleted' : shelf.lastFailureMessage ??
              'The session could not be deleted.',
        ),
      ),
    );
  }
}

/// Totals for the sessions currently listed.
class _HistorySummary extends StatelessWidget {
  final List<ReadingSession> sessions;

  const _HistorySummary({required this.sessions});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final pages = sessions.fold(0, (sum, s) => sum + s.pagesRead);
    final minutes = sessions.fold(0, (sum, s) => sum + s.duration.inMinutes);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Row(
        children: [
          _SummaryItem(
            value: '${sessions.length}',
            label: 'SESSIONS',
          ),
          _Divider(color: c.divider),
          _SummaryItem(value: '$pages', label: 'PAGES'),
          _Divider(color: c.divider),
          _SummaryItem(
            value: minutes < 60
                ? '${minutes}m'
                : '${(minutes / 60).toStringAsFixed(1)}h',
            label: 'TIME',
          ),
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
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTextStyles.headlineMedium.copyWith(color: c.ink),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            style: AppTextStyles.sectionHeader.copyWith(
              color: c.inkTertiary,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  final Color color;

  const _Divider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 30, color: color);
  }
}

class _HistoryError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _HistoryError({required this.message, required this.onRetry});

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
              message,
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