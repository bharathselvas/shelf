import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoButton;
import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../../domain/services/shelf_query.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../widgets/search_sheet.dart';
import '../widgets/manual_book_sheet.dart';
import '../../../../core/widgets/shelf_large_title_page.dart';
import '../../../../core/widgets/shelf_segmented.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_dialogs.dart';
import '../../../../core/platform/haptics.dart';

/// The reader's own library: search, filter, sort and quick actions.
///
/// This is a **local** library view. Readers can add a book manually or use
/// Google Books discovery; everything on this screen works with no network.
///
/// The Figma-inspired layout is preserved — header, status tabs and a 3-up
/// grid — and the additions (search field, summary counts, sort control,
/// per-card actions) sit inside that structure rather than replacing it.
class ShelfScreen extends StatefulWidget {
  const ShelfScreen({super.key, this.sourceFilter, this.onClearSourceFilter});

  final String? sourceFilter;
  final VoidCallback? onClearSourceFilter;

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen> {
  final _searchController = TextEditingController();

  ShelfQuery _query = const ShelfQuery();

  /// Last-read instant per book, filled in from persisted sessions.
  Map<String, DateTime?> _lastRead = const {};

  /// Finished books sorted by how recently they reached FINISHED.
  Map<String, DateTime> _finishedAt = const {};

  int _loadedRevision = -1;

  /// True when the last attempt to read sessions for the recency sorts failed.
  /// The previous metadata is kept, and the reader is told and offered a retry
  /// rather than being shown an order built from "no sessions".
  bool _sortMetadataFailed = false;

  @override
  void didUpdateWidget(covariant ShelfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sourceFilter != widget.sourceFilter) {
      _query = const ShelfQuery();
      _searchController.clear();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Rebuilds the read-order metadata whenever the library or its sessions
  /// change, since "recently read" is not derivable from the shelf alone.
  ///
  /// A failed read is not propagated: this runs off a build, where an
  /// escaping exception would be an unhandled async error. Instead the last
  /// good metadata is kept and [_sortMetadataFailed] makes the screen say so,
  /// with a retry, whenever a "recently…" sort is the active order. A failed
  /// read is never treated as "this reader has no sessions".
  Future<void> _syncSortMetadata(ShelfState shelf) async {
    if (_loadedRevision == shelf.revision) return;
    _loadedRevision = shelf.revision;
    final List<ReadingSession> sessions;
    try {
      sessions = await shelf.allSessions();
    } catch (_) {
      if (!mounted) return;
      setState(() => _sortMetadataFailed = true);
      return;
    }
    final last = <String, DateTime?>{};
    final finished = <String, DateTime>{};
    for (final session in sessions) {
      final existing = last[session.bookId];
      if (existing == null || session.endedAt.isAfter(existing)) {
        last[session.bookId] = session.endedAt;
      }
    }
    // The shelf stores current status, not when a book was finished. Using the
    // last reading session of a now-finished book is the closest honest
    // approximation, and it is derived from real data.
    for (final book in shelf.finishedBooks) {
      final when = last[book.id];
      if (when != null) finished[book.id] = when;
    }
    if (!mounted) return;
    setState(() {
      _lastRead = last;
      _finishedAt = finished;
      _sortMetadataFailed = false;
    });
  }

  void _retrySortMetadata() {
    _loadedRevision = -1;
    unawaited(_syncSortMetadata(ShelfScope.read(context)));
  }

  Future<void> _openSearch() async {
    final choice = await showModalBottomSheet<String>(
      useRootNavigator: true,
      context: context,
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screenPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(AppIcons.pencil),
                title: const Text('Add manually'),
                subtitle: const Text('Save a book without internet'),
                onTap: () => Navigator.pop(context, 'manual'),
              ),
              ListTile(
                leading: const Icon(AppIcons.globe),
                title: const Text('Search Google Books'),
                subtitle: const Text('Find public book details online'),
                onTap: () => Navigator.pop(context, 'search'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'manual') {
      final title = await showModalBottomSheet<String>(
        useRootNavigator: true,
        context: context,
        isScrollControlled: true,
        builder: (_) => const ManualBookSheet(),
      );
      if (title != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$title added to your shelf')));
      }
      return;
    }
    unawaited(
      showModalBottomSheet<void>(
        useRootNavigator: true,
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const SearchSheet(),
      ),
    );
  }

  void _setFilter(ShelfFilter filter) =>
      setState(() => _query = _query.copyWith(filter: filter));

  void _setSort(ShelfSort sort) =>
      setState(() => _query = _query.copyWith(sort: sort));

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = _query.copyWith(query: ''));
  }

  /// The Sort bar button.
  Widget _sortControl(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Sort shelf, currently ${_query.sort.label}',
      excludeSemantics: true,
      child: InkWell(
        onTap: _openSortSheet,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTap),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.chevronUpChevronDown, size: 17, color: c.primary),
                const SizedBox(width: 3),
                Text(
                  'Sort',
                  style: AppTextStyles.bodyLarge.copyWith(color: c.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openSortSheet() async {
    final picked = await showModalBottomSheet<ShelfSort>(
      useRootNavigator: true,
      context: context,
      builder: (_) => _SortSheet(current: _query.sort),
    );
    if (picked != null) _setSort(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    unawaited(_syncSortMetadata(shelf));

    final summary = ShelfSummary.of(shelf.allBooks);
    final searchedBooks = _query.apply(
      shelf.allBooks,
      lastReadByBookId: _lastRead,
      finishedAtByBookId: _finishedAt,
    );
    final books = widget.sourceFilter == null
        ? searchedBooks
        : searchedBooks
              .where((book) => book.book.source == widget.sourceFilter)
              .toList();

    final topContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: TextField(
            controller: _searchController,
            onChanged: (value) =>
                setState(() => _query = _query.copyWith(query: value)),
            textInputAction: TextInputAction.search,
            style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
            // iOS search field: 36pt, 10pt corners, a quiet grey fill.
            decoration: InputDecoration(
              hintText: 'Search your shelf',
              isDense: true,
              filled: true,
              fillColor: c.cardMuted,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              prefixIconConstraints: const BoxConstraints(minWidth: 32),
              prefixIcon: Icon(
                AppIcons.search,
                size: 18,
                color: c.inkSecondary,
              ),
              suffixIcon: _query.hasQuery
                  ? IconButton(
                      onPressed: _clearSearch,
                      icon: const Icon(AppIcons.xmark, size: 18),
                      tooltip: 'Clear search',
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _ShelfSummaryBar(summary: summary, showingCount: books.length),
        if (_sortMetadataFailed &&
            (_query.sort == ShelfSort.recentlyRead ||
                _query.sort == ShelfSort.recentlyFinished)) ...[
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenPadding,
            ),
            child: LoadFailure(
              centered: false,
              message:
                  'Your reading sessions could not be loaded, so this order '
                  'may be out of date.',
              onRetry: _retrySortMetadata,
            ),
          ),
        ],
        if (widget.sourceFilter case final source?) ...[
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenPadding,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: InputChip(
                label: Text('Source: $source'),
                onDeleted: () {
                  final clear = widget.onClearSourceFilter;
                  if (clear != null) {
                    clear();
                  } else {
                    Navigator.maybePop(context);
                  }
                },
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: ShelfSegmented<ShelfFilter>(
            values: ShelfFilter.values,
            labelOf: (filter) => filter.label,
            selected: _query.filter,
            onChanged: _setFilter,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: ShelfContentFrame(
          maxWidth: 1040,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Large text takes a column away so titles stay legible.
              final largeText = MediaQuery.textScalerOf(context).scale(10) > 15;
              final columns =
                  (constraints.maxWidth >= 900
                      ? 5
                      : constraints.maxWidth >= 600
                      ? 4
                      : 3) -
                  (largeText ? 1 : 0);
              const spacing = AppSpacing.md;
              final columnWidth =
                  (constraints.maxWidth -
                      AppSpacing.screenPadding * 2 -
                      spacing * (columns - 1)) /
                  columns;
              final gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisExtent: BookGridCard.heightFor(context, columnWidth),
                crossAxisSpacing: spacing,
                mainAxisSpacing: AppSpacing.lg,
              );

              // One scroll view at every height: the header scrolls with the
              // grid, so larger text or an inline notice can never squeeze
              // the grid out of a fixed column.
              return CustomScrollView(
                slivers: [
                  ShelfSliverNavBar(
                    title: 'Your shelf',
                    showBorder: false,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _sortControl(context),
                        Tooltip(
                          message: 'Add a book',
                          child: CupertinoButton(
                            onPressed: _openSearch,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size.square(AppSpacing.minTap),
                            child: Icon(
                              AppIcons.add,
                              size: 26,
                              color: c.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(child: topContent),
                  if (books.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(
                        query: _query,
                        shelfIsEmpty: shelf.bookCount == 0,
                        sourceFilter: widget.sourceFilter,
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenPadding,
                        0,
                        AppSpacing.screenPadding,
                        AppSpacing.xxxl,
                      ),
                      sliver: SliverGrid(
                        gridDelegate: gridDelegate,
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => BookGridCard(
                            book: books[index],
                            onTap: () => _openBook(books[index]),
                            onAction: _performAction,
                          ),
                          childCount: books.length,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _openBook(ShelfBook book) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BookDetailScreen(book: book)),
    );
  }

  /// The quick actions available from a shelf card.
  ///
  /// Each one is the real application operation, and each one that can lose
  /// something (removing a book) is confirmed first.
  /// Runs a quick action from a shelf card.
  ///
  /// `details` is handled here rather than in the repository, because opening a
  /// screen is a navigation concern rather than a state transition.
  Future<void> _performAction(String action, ShelfBook book) async {
    final shelf = ShelfScope.read(context);
    if (action == 'details') {
      _openBook(book);
      return;
    }
    final title = book.title;

    switch (action) {
      case 'startReading':
        final ok = await shelf.startReading(book.id);
        _report(ok, ok ? 'Now reading $title' : shelf.lastFailureMessage);
      case 'finish':
        final ok = await shelf.markFinished(book.id);
        if (ok) Haptics.success();
        _report(ok, ok ? 'Finished $title' : shelf.lastFailureMessage);
      case 'wantToRead':
        final ok = await shelf.moveToWantToRead(book.id);
        _report(ok, ok ? 'Moved to Want to Read' : shelf.lastFailureMessage);
      case 'remove':
        final confirmed = await _confirmRemove(book);
        if (!confirmed || !mounted) return;
        final removed = await shelf.removeBook(book.id);
        _report(removed, removed ? 'Removed $title' : shelf.lastFailureMessage);
    }
  }

  void _report(bool ok, String? message) {
    if (!mounted) return;
    // Never `message!` on success: an `ok == true` with no message threw here,
    // and a snackbar with empty content looks like a rendering bug rather than
    // a message. A caller that has nothing to say gets a plain fallback.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? message ?? 'Done.'
              : message ?? 'That change could not be saved.',
        ),
      ),
    );
  }

  Future<bool> _confirmRemove(ShelfBook book) async {
    final shelf = ShelfScope.read(context);
    // The session count is read first, so the confirmation can say exactly what
    // removing the book will also remove rather than a vague "and its data".
    // A failed read only costs the reader that extra detail: the rows still go
    // with the book through `ON DELETE CASCADE`, so the count is a courtesy,
    // not the thing being confirmed.
    List<ReadingSession>? sessions;
    try {
      sessions = await shelf.bookHistory(book.id);
    } catch (_) {
      // The database will still cascade-delete the history. Do not claim that
      // there are no sessions merely because their count could not be read.
      sessions = null;
    }
    if (!mounted) return false;
    final confirmed = await showShelfConfirm(
      context,
      title: 'Remove this book?',
      message:
          '${book.title} will be removed from your shelf'
          '${sessions == null
              ? ', along with its reading history and private content.'
              : sessions.isEmpty
              ? '.'
              : ', along with ${sessions.length} recorded '
                    '${sessions.length == 1 ? 'session' : 'sessions'} and its private content.'}',
      confirmLabel: 'Remove',
    );
    return confirmed == true;
  }
}

/// Header row: title and the add-book control.
/// The four real counts, plus how many of the library are currently on screen.
///
/// The "showing N" line only appears when the grid is not showing everything,
/// so it explains a short list instead of being noise on an unfiltered shelf.
class _ShelfSummaryBar extends StatelessWidget {
  final ShelfSummary summary;

  /// How many books the current search/filter actually produced.
  final int showingCount;

  const _ShelfSummaryBar({required this.summary, required this.showingCount});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final items = <(String, int)>[
      ('TOTAL', summary.total),
      ('READING', summary.reading),
      ('WANT', summary.wantToRead),
      ('FINISHED', summary.finished),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: Row(
            children: [
              for (final item in items)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${item.$2}',
                        style: AppTextStyles.titleMedium.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      // Scales down rather than clipping "READIN" at large
                      // text sizes.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.$1,
                          maxLines: 1,
                          style: AppTextStyles.labelSmall.copyWith(
                            color: c.inkTertiary,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (showingCount < summary.total)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenPadding,
              AppSpacing.xs,
              AppSpacing.screenPadding,
              0,
            ),
            child: Text(
              'Showing $showingCount of ${summary.total}',
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ),
      ],
    );
  }
}

class _SortSheet extends StatelessWidget {
  final ShelfSort current;

  const _SortSheet({required this.current});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // Scrolls: a modal sheet is capped at 9/16 of the screen, which six rows
    // exceed on a landscape phone or at large text sizes.
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                AppSpacing.xl,
                AppSpacing.screenPadding,
                AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Sort by',
                  style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                ),
              ),
            ),
            // A plain list of selectable rows rather than RadioListTile: the
            // group-value API it needs is deprecated, and this is the same
            // affordance without the churn.
            for (final sort in ShelfSort.values)
              ListTile(
                onTap: () => Navigator.pop(context, sort),
                selected: sort == current,
                leading: Icon(
                  sort == current
                      ? AppIcons.checkmarkCircleFill
                      : AppIcons.circle,
                  size: 20,
                  color: sort == current ? c.primary : c.inkTertiary,
                ),
                title: Text(
                  sort.label,
                  style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
                ),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

/// Honest empty states: an empty library and an empty *result* are different
/// problems with different words.
class _EmptyState extends StatelessWidget {
  final ShelfQuery query;
  final bool shelfIsEmpty;
  final String? sourceFilter;

  const _EmptyState({
    required this.query,
    required this.shelfIsEmpty,
    this.sourceFilter,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    if (shelfIsEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(AppIcons.book, size: 56, color: c.navInactive),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Your shelf is empty',
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
              ),
              const SizedBox(height: 6),
              Text(
                'Tap + to search Google Books and add a book.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
              ),
            ],
          ),
        ),
      );
    }

    // Books exist, but the current search or filter hides them all.
    final searching = query.hasQuery;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              searching ? AppIcons.search : AppIcons.book,
              size: 56,
              color: c.navInactive,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              searching
                  ? 'No books match "${query.query.trim()}"'
                  : sourceFilter != null
                  ? 'No books from $sourceFilter'
                  : 'No books in "${query.filter.label}"',
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const SizedBox(height: 6),
            Text(
              searching
                  ? 'Try a different title or author.'
                  : sourceFilter != null
                  ? 'Books with this source will appear here.'
                  : 'Books you mark as ${query.filter.label.toLowerCase()} '
                        'will appear here.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
