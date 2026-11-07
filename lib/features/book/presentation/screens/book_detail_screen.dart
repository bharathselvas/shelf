import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/reading_status_label.dart';
import '../../../../app/state/book_content.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book.dart';
import '../../../../domain/models/book_extras.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/reading_status.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../home/presentation/widgets/page_stepper_widget.dart';
import '../../../session/presentation/session_display.dart';
import '../../../session/presentation/widgets/reading_session_panel.dart';
import '../../../session/presentation/widgets/session_editor_form.dart';
import '../../../session/presentation/widgets/session_history_list.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../widgets/book_content_editor.dart';
import '../widgets/book_content_sections.dart';
import '../widgets/book_cover_widget.dart';

/// The main workspace for a single book.
///
/// Everything here is the real state of that book: its catalogue metadata, its
/// reading progress, its recorded sessions and their totals, the reader's own
/// notes, bookmarks, quotes and rating, and the actions that change any of it.
///
/// The book shown is resolved from the shared shelf state when it is on the
/// shelf, so status and progress are always current even if something else
/// changed them. The only case where [widget.book] is used directly is an
/// un-added catalogue book, which offers "Add to Shelf".
class BookDetailScreen extends StatefulWidget {
  final ShelfBook book;

  const BookDetailScreen({super.key, required this.book});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  bool _isExpanded = false;

  late Future<_BookDetailData> _data;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_BookDetailData> _load() async {
    final shelf = ShelfScope.read(context);
    final bookId = widget.book.id;
    return _BookDetailData(
      history: await shelf.bookStats(bookId),
      content: await shelf.bookContent(bookId),
    );
  }

  /// Re-reads sessions and content after any change.
  ///
  /// Keyed on the shelf's revision as well as an explicit counter, so ending a
  /// session from this screen (which changes state without going through
  /// [_reload]) still refreshes the history below it.
  int _reloadKey = 0;
  int _seenRevision = -1;

  void _reload() => setState(() {
    _reloadKey++;
    _data = _load();
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    final onShelf = shelf.bookById(widget.book.id);
    final book = onShelf ?? widget.book;
    final contentEnabled = shelf.libraryContentSupported && onShelf != null;

    if (_seenRevision != shelf.revision) {
      _seenRevision = shelf.revision;
      _reloadKey++;
      _data = _load();
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _DetailHeader(book: book, onShelf: onShelf != null),
            Expanded(
              child: FutureBuilder<_BookDetailData>(
                key: ValueKey(_reloadKey),
                future: _data,
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  if (data == null && onShelf != null) {
                    // `data == null` covers both "still loading" and "failed".
                    // Treating a failed read as still-loading strands the reader
                    // on a spinner that will never resolve, with no way back.
                    if (snapshot.hasError) {
                      return LoadFailure(
                        message:
                            'This book\'s reading history could not be loaded.',
                        onRetry: _reload,
                      );
                    }
                    return const Center(child: CircularProgressIndicator());
                  }
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screenPadding,
                    ),
                    child: ShelfContentFrame(
                      maxWidth: 720,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 16),
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 200),
                              child: BookCoverWidget(
                                book: book.book,
                                borderRadius: AppRadii.md,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Text(
                            book.title,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.headlineLarge.copyWith(
                              fontSize: 22,
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Center(
                            child: Text(
                              book.author,
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                          ),
                          if (book.genres.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Center(
                              child: Text(
                                book.genres.join(' · '),
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: c.inkTertiary,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),

                          _StatusRow(book: book),
                          const SizedBox(height: AppSpacing.lg),

                          if (!book.isWantToRead) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                              child: LinearProgressIndicator(
                                value: book.totalPages == null
                                    ? null
                                    : book.progressPercent,
                                minHeight: 3,
                                backgroundColor: c.track,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  book.isFinished ? c.success : c.primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],

                          _PrimaryAction(book: book, onShelf: onShelf != null),
                          const SizedBox(height: AppSpacing.xl),

                          if (onShelf != null) ...[
                            ReadingSessionPanel(bookId: book.id),
                            const SizedBox(height: AppSpacing.md),

                            // Manual entry: reading the reader did but has not
                            // logged, which is the main gap a session log has.
                            if (shelf.sessionsSupported)
                              OutlinedButton.icon(
                                onPressed: _openAddSession,
                                icon: Icon(
                                  Icons.history_toggle_off,
                                  size: 18,
                                  color: c.primary,
                                ),
                                label: const Text('Add a past session'),
                              ),
                            const SizedBox(height: AppSpacing.xl),

                            if (book.isReading) ...[
                              PageStepperWidget(
                                label: 'Current page',
                                currentPage: book.currentPage,
                                onDecrement: () => shelf.updatePage(
                                  book.id,
                                  book.currentPage - 1,
                                ),
                                onIncrement: () => shelf.updatePage(
                                  book.id,
                                  book.currentPage + 1,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                            ],

                            if (data != null) ...[
                              _BookStats(history: data.history),
                              _BookReadingHistory(
                                history: data.history,
                                onEdit: _openEditSession,
                                onDelete: _deleteSession,
                                canEdit: shelf.sessionsSupported,
                              ),

                              Divider(
                                height: AppSpacing.xxxl,
                                color: c.divider,
                              ),

                              BookNotesSection(
                                bookId: book.id,
                                currentPage: book.currentPage,
                                totalPages: book.totalPages,
                                enabled: contentEnabled,
                                notes: data.content.notes,
                                onAdd: (bookId, text, page) async {
                                  final ok = await ShelfScope.read(context)
                                      .addNote(
                                        bookId: bookId,
                                        text: text,
                                        page: page,
                                      );
                                  _reportContent(ok, 'Note saved');
                                },
                                onEdit: (id, text, page) async {
                                  final ok = await ShelfScope.read(
                                    context,
                                  ).updateNote(id: id, text: text, page: page);
                                  _reportContent(ok, 'Note updated');
                                },
                                onDelete: (id) => _confirmDeleteContent(
                                  kind: 'note',
                                  delete: () =>
                                      ShelfScope.read(context).deleteNote(id),
                                ),
                              ),
                              BookBookmarksSection(
                                bookId: book.id,
                                currentPage: book.currentPage,
                                totalPages: book.totalPages,
                                enabled: contentEnabled,
                                bookmarks: data.content.bookmarks,
                                onAdd: (bookId, page, label) async {
                                  final ok = await ShelfScope.read(context)
                                      .addBookmark(
                                        bookId: bookId,
                                        page: page,
                                        label: label,
                                      );
                                  _reportContent(ok, 'Bookmark saved');
                                },
                                onDelete: (id) => _confirmDeleteContent(
                                  kind: 'bookmark',
                                  delete: () =>
                                      ShelfScope.read(context)
                                          .deleteBookmark(id),
                                ),
                              ),
                              BookQuotesSection(
                                bookId: book.id,
                                currentPage: book.currentPage,
                                totalPages: book.totalPages,
                                enabled: contentEnabled,
                                quotes: data.content.quotes,
                                onAdd: (bookId, text, page) async {
                                  final ok = await ShelfScope.read(context)
                                      .addQuote(
                                        bookId: bookId,
                                        text: text,
                                        page: page,
                                      );
                                  _reportContent(ok, 'Quote saved');
                                },
                                onEdit: (id, text, page) async {
                                  final ok = await ShelfScope.read(
                                    context,
                                  ).updateQuote(id: id, text: text, page: page);
                                  _reportContent(ok, 'Quote updated');
                                },
                                onDelete: (id) => _confirmDeleteContent(
                                  kind: 'quote',
                                  delete: () =>
                                      ShelfScope.read(context).deleteQuote(id),
                                ),
                              ),
                              _ReviewSection(
                                review: data.content.review,
                                onEdit: _openReviewEditor,
                                onRemove: _removeReview,
                              ),
                            ],
                          ],

                          Divider(height: AppSpacing.xxxl, color: c.divider),
                          const SizedBox(height: AppSpacing.xl),

                          Text(
                            'Synopsis',
                            style: AppTextStyles.headlineSmall.copyWith(
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _Synopsis(
                            synopsis: book.synopsis,
                            expanded: _isExpanded,
                            onToggle: () =>
                                setState(() => _isExpanded = !_isExpanded),
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          _BookInfoRows(book: book.book),

                          if (book.book.previewLink != null ||
                              book.book.infoLink != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.lg,
                              children: [
                                if (book.book.previewLink != null)
                                  _ExternalLink(
                                    label: 'Preview',
                                    url: book.book.previewLink!,
                                  ),
                                if (book.book.infoLink != null)
                                  _ExternalLink(
                                    label: 'More info',
                                    url: book.book.infoLink!,
                                  ),
                              ],
                            ),
                          ],

                          if (_saleInfo(book.book) != null) ...[
                            const SizedBox(height: AppSpacing.lg),
                            Text(
                              _saleInfo(book.book)!,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                            if (book.book.buyLink != null)
                              _ExternalLink(
                                label: 'Buy',
                                url: book.book.buyLink!,
                              ),
                          ],

                          const SizedBox(height: 40),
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

  void _reportContent(bool ok, String success) {
    if (!mounted) return;
    final shelf = ShelfScope.read(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? success : shelf.lastFailureMessage ?? 'Not saved'),
      ),
    );
    if (ok) _reload();
  }

  Future<void> _confirmDeleteContent({
    required String kind,
    required Future<bool> Function() delete,
  }) async {
    final c = context.c;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete this $kind?'),
        content: Text(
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
    if (confirmed != true) return;
    _reportContent(await delete(), _deletedMessage(kind));
  }

  /// The confirmation snackbar for a deleted item, capitalised and specific.
  static String _deletedMessage(String kind) => switch (kind) {
    'note' => 'Note deleted',
    'bookmark' => 'Bookmark deleted',
    'quote' => 'Quote deleted',
    _ => 'Deleted',
  };

  Future<void> _openReviewEditor() async {
    final shelf = ShelfScope.read(context);
    final existing = (await shelf.bookContent(widget.book.id)).review;
    if (!mounted) return;
    final result = await showModalBottomSheet<({int rating, String review})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReviewEditorSheet(
        // 0 = unrated, so the editor opens on an empty rating the reader fills
        // in, rather than on a default star count nobody chose.
        initialRating: existing?.rating ?? 0,
        initialReview: existing?.review,
      ),
    );
    if (result == null || !mounted) return;
    final ok = await shelf.setReview(
      bookId: widget.book.id,
      rating: result.rating,
      review: result.review.isEmpty ? null : result.review,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Review saved' : shelf.lastFailureMessage ?? 'Not saved',
        ),
      ),
    );
    if (ok) _reload();
  }

  Future<void> _removeReview() async {
    final c = context.c;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove your rating?'),
        content: Text(
          'Your rating and review for this book will be deleted.',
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final shelf = ShelfScope.read(context);
    final ok = await shelf.deleteReview(widget.book.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Rating removed' : shelf.lastFailureMessage ?? 'Not removed',
        ),
      ),
    );
    if (ok) _reload();
  }

  Future<void> _openAddSession() async {
    final shelf = ShelfScope.read(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SessionEditorForm(
          books: [
            for (final entry in shelf.allBooks)
              (id: entry.id, title: entry.title),
          ],
          initialBookId: widget.book.id,
          nowLocal: shelf.nowLocal,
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
    );
    if (saved == true) _reload();
  }

  Future<void> _openEditSession(ReadingSession session) async {
    final shelf = ShelfScope.read(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SessionEditorForm(
          session: session,
          books: [
            for (final entry in shelf.allBooks)
              (id: entry.id, title: entry.title),
          ],
          nowLocal: shelf.nowLocal,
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
    );
    if (saved == true) _reload();
  }

  Future<void> _deleteSession(ReadingSession session) async {
    final c = context.c;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this session?'),
        content: Text(
          '${formatSessionPages(session.pagesRead)} in '
          '${formatSessionDuration(session.duration)} on '
          '${formatSessionDay(session.startedAt.toLocal())}.\n\n'
          'Your history, analytics and streak will update.',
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
    final ok = await ShelfScope.read(context).deleteSession(session.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Session deleted' : 'Could not delete')),
    );
    if (ok) _reload();
  }
}

/// Sessions and content for one book, loaded together.
/// Sessions and content for one book, loaded together.
class _BookDetailData {
  final BookReadingHistory history;
  final BookContent content;

  const _BookDetailData({required this.history, required this.content});
}

class _DetailHeader extends StatelessWidget {
  final ShelfBook book;
  final bool onShelf;

  const _DetailHeader({required this.book, required this.onShelf});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    return Padding(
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
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            tooltip: 'Back',
          ),
          const Spacer(),
          if (onShelf)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz, size: 24, color: c.ink),
              tooltip: 'More actions for ${book.title}',
              onSelected: (value) => _onMenu(context, shelf, value),
              itemBuilder: (_) => [
                if (!book.isWantToRead)
                  const PopupMenuItem(
                    value: 'wantToRead',
                    child: Text('Move to Want to Read'),
                  ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Remove from Shelf'),
                ),
              ],
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }

  Future<void> _onMenu(
    BuildContext context,
    ShelfState shelf,
    String value,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    switch (value) {
      case 'wantToRead':
        final ok = await shelf.moveToWantToRead(book.id);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              ok ? '${book.title} moved to Want to Read' : _reason(shelf),
            ),
          ),
        );
      case 'remove':
        final removed = await shelf.removeBook(book.id);
        if (removed) {
          navigator.pop();
        } else {
          // Staying put is the honest outcome: the book is still on the shelf,
          // so navigating away would show a detail page for nothing.
          messenger.showSnackBar(SnackBar(content: Text(_reason(shelf))));
        }
    }
  }
}

/// Why the last shelf mutation was refused, as something worth reading.
///
/// `lastFailureMessage` is null when the state recorded no reason, which would
/// otherwise produce a snackbar with empty content — an empty bar that looks
/// like a rendering bug rather than a message.
String _reason(ShelfState shelf) =>
    shelf.lastFailureMessage ?? 'That change could not be saved.';

/// Book-level reading statistics, all derived from recorded sessions.
class _BookStats extends StatelessWidget {
  final BookReadingHistory history;

  const _BookStats({required this.history});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final items = <(String, String)>[
      ('PAGES READ', '${history.pagesRead}'),
      ('READING TIME', _minutes(history.totalTime.inMinutes)),
      ('SESSIONS', '${history.sessionCount}'),
      (
        'AVG / SESSION',
        history.isEmpty ? '—' : _minutes(history.averageSession.inMinutes),
      ),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.xl),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BOOK STATISTICS',
            style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 500 ? 4 : 2;
              final gap = AppSpacing.md;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: AppSpacing.md,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: width,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.$2,
                            style: AppTextStyles.headlineSmall.copyWith(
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
          if (!history.isEmpty && history.lastReadAt != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Last read ${formatSessionDay(history.lastReadAt!.toLocal())}',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ],
          if (history.isEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No sessions recorded for this book yet.',
              style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
            ),
          ],
        ],
      ),
    );
  }

  static String _minutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

/// This book's recorded sessions, editable and deletable.
class _BookReadingHistory extends StatelessWidget {
  final BookReadingHistory history;
  final void Function(ReadingSession) onEdit;
  final void Function(ReadingSession) onDelete;
  final bool canEdit;

  const _BookReadingHistory({
    required this.history,
    required this.onEdit,
    required this.onDelete,
    required this.canEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'READING HISTORY',
          style: AppTextStyles.sectionHeader.copyWith(
            color: context.c.inkSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SessionHistoryList(
          sessions: history.sessions,
          onEdit: canEdit ? onEdit : null,
          onDelete: canEdit ? (s) async => onDelete(s) : null,
        ),
      ],
    );
  }
}

/// The reader's private rating and review for this book.
///
/// Purely personal: there is no public review, no aggregation and nothing
/// leaves the device.
class _ReviewSection extends StatelessWidget {
  final Review? review;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  const _ReviewSection({
    required this.review,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final enabled = ShelfScope.of(context).libraryContentSupported;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.star_outline_rounded, size: 14, color: c.inkSecondary),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'YOUR REVIEW',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const Spacer(),
            if (enabled)
              TextButton.icon(
                onPressed: onEdit,
                icon: Icon(
                  review == null ? Icons.add : Icons.edit_outlined,
                  size: 15,
                  color: c.primary,
                ),
                label: Text(
                  review == null ? 'Rate' : 'Edit',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (review == null)
          Text(
            enabled
                ? 'Not rated yet. Ratings and reviews stay private to you.'
                : 'Ratings are not available on this device.',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
          )
        else ...[
          Semantics(
            label: 'Your rating: ${review!.rating} out of 5',
            child: ExcludeSemantics(
              child: StarRating(rating: review!.rating, size: 22),
            ),
          ),
          if (review!.hasText) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              review!.review!,
              style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
            ),
          ],
          if (enabled) ...[
            const SizedBox(height: AppSpacing.sm),
            TextButton.icon(
              onPressed: onRemove,
              icon: Icon(Icons.delete_outline, size: 15, color: c.danger),
              label: Text(
                'Remove rating',
                style: AppTextStyles.labelMedium.copyWith(color: c.danger),
              ),
            ),
          ],
        ],
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}

class _Synopsis extends StatelessWidget {
  final String? synopsis;
  final bool expanded;
  final VoidCallback onToggle;

  const _Synopsis({
    required this.synopsis,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final text = synopsis;
    if (text == null || text.isEmpty) {
      return Text(
        'No description available.',
        style: AppTextStyles.bodyLarge.copyWith(color: c.inkSecondary),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedCrossFade(
          firstChild: Text(
            text,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodyLarge.copyWith(
              color: c.inkSecondary,
              height: 1.7,
            ),
          ),
          secondChild: Text(
            text,
            style: AppTextStyles.bodyLarge.copyWith(
              color: c.inkSecondary,
              height: 1.7,
            ),
          ),
          crossFadeState: expanded
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
        const SizedBox(height: AppSpacing.xs),
        InkWell(
          onTap: onToggle,
          child: Text(
            expanded ? 'show less' : 'read more',
            style: AppTextStyles.bodySmall.copyWith(
              color: c.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Builds only the metadata rows the provider actually supplied.
class _BookInfoRows extends StatelessWidget {
  final Book book;

  const _BookInfoRows({required this.book});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      if (book.publisher != null) _row(context, 'Publisher', book.publisher!),
      if (book.publishedDate != null)
        _row(context, 'Published', book.publishedDate!),
      if (book.language != null)
        _row(context, 'Language', book.language!.toUpperCase()),
      if (book.isbn13 != null) _row(context, 'ISBN-13', book.isbn13!),
      if (book.isbn10 != null) _row(context, 'ISBN-10', book.isbn10!),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget _row(BuildContext context, String label, String value) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Text(
            '$label:  ',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.bodySmall.copyWith(color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// A link out to Google Books or a retailer.
///
/// These URLs arrive from a third-party API, so they are untrusted input. The
/// old version passed them straight to `launchUrl` and ignored the result, so a
/// link that no installed app could handle was a completely silent dead tap,
/// and a malformed one could throw straight out of the build method.
///
/// Three things follow from "untrusted input that must not fail silently":
///
/// * only `http`/`https` are launchable, so provider data can never smuggle in
///   another scheme;
/// * a parse failure, a `false` result, or a thrown platform exception all end
///   in one honest message rather than nothing;
/// * the control is a real button with a 48dp target and a semantic label, not
///   bare text in an [InkWell].
class _ExternalLink extends StatefulWidget {
  final String label;
  final String url;

  const _ExternalLink({required this.label, required this.url});

  @override
  State<_ExternalLink> createState() => _ExternalLinkState();
}

class _ExternalLinkState extends State<_ExternalLink> {
  bool _busy = false;

  /// [widget.url] if it is an absolute http(s) URL the platform can be asked
  /// to open, otherwise `null`.
  Uri? get _launchable {
    final parsed = Uri.tryParse(widget.url);
    if (parsed == null) return null;
    if (!parsed.hasScheme || parsed.host.isEmpty) return null;
    if (parsed.scheme != 'http' && parsed.scheme != 'https') return null;
    return parsed;
  }

  Future<void> _open() async {
    final uri = _launchable;
    if (uri == null || _busy) return;

    setState(() => _busy = true);
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      // A missing browser, a denied intent, or a platform exception: all of
      // them mean the same thing to the reader, and none of them should take
      // the screen down with them.
      opened = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    if (!opened) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not open the ${widget.label} link.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final enabled = _launchable != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: '${widget.label} — opens outside Shelf',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          // A disabled link stays visible but is honestly inert, rather than
          // offering a tap that does nothing.
          onTap: enabled && !_busy ? _open : null,
          // The old version was bare text: well under the 48dp target.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                widget.label,
                style: AppTextStyles.bodySmall.copyWith(
                  color: enabled ? c.primary : c.inkTertiary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Human-readable sale line, or null when the provider gave no retail info.
String? _saleInfo(Book book) {
  if (book.saleability == null) return null;
  final parts = <String>[book.saleability!.replaceAll('_', ' ').toLowerCase()];
  if (book.retailPrice != null) {
    parts.add('${book.retailPrice} ${book.retailPriceCurrency ?? ''}'.trim());
  } else if (book.listPrice != null) {
    parts.add('${book.listPrice} ${book.listPriceCurrency ?? ''}'.trim());
  }
  return parts.join(' · ');
}

/// The single next step available for a book in its current state.
class _PrimaryAction extends StatelessWidget {
  final ShelfBook book;
  final bool onShelf;

  const _PrimaryAction({required this.book, required this.onShelf});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final c = context.c;
    final messenger = ScaffoldMessenger.of(context);

    final String label;
    final VoidCallback onPressed;
    final IconData icon;

    if (!onShelf) {
      label = 'Add to Shelf';
      icon = Icons.add;
      onPressed = () async {
        final ok = await shelf.addBook(book.book);
        // A refused add says why. Silently returning left the reader tapping a
        // button that looked broken, which is how "Add to Shelf" failed on a
        // book that was already there.
        messenger.showSnackBar(
          SnackBar(
            content: Text(ok ? '${book.title} added to shelf' : _reason(shelf)),
          ),
        );
      };
    } else if (book.isWantToRead) {
      label = 'Start Reading';
      icon = Icons.menu_book_outlined;
      onPressed = () async {
        final ok = await shelf.startReading(book.id);
        if (ok) return;
        messenger.showSnackBar(SnackBar(content: Text(_reason(shelf))));
      };
    } else if (book.isReading) {
      label = 'Mark as Finished';
      icon = Icons.check;
      onPressed = () async {
        final ok = await shelf.finish(book.id);
        messenger.showSnackBar(
          SnackBar(
            content: Text(ok ? 'Finished ${book.title}' : _reason(shelf)),
          ),
        );
      };
    } else {
      label = 'Read Again';
      icon = Icons.replay;
      onPressed = () async {
        final ok = await shelf.moveToWantToRead(book.id);
        if (ok) return;
        messenger.showSnackBar(SnackBar(content: Text(_reason(shelf))));
      };
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: c.onPrimary),
            const SizedBox(width: AppSpacing.sm),
            // Flexible: a long action label ("Start Reading Session") did
            // not fit beside its icon at a large text scale.
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineSmall.copyWith(
                  color: c.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final ShelfBook book;

  const _StatusRow({required this.book});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (fg, bg) = switch (book.status) {
      ReadingStatus.reading => (c.readingTag, c.readingTagBg),
      ReadingStatus.finished => (c.finishedTag, c.finishedTagBg),
      ReadingStatus.wantToRead => (c.wantTag, c.wantTagBg),
    };

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Text(
            book.status.label,
            style: AppTextStyles.labelSmall.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            book.totalPages == null
                ? 'Page ${book.currentPage}'
                : '${book.currentPage} of ${book.totalPages} pages',
            style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
          ),
        ),
      ],
    );
  }
}
