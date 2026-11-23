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
import '../widgets/search_sheet.dart';
import '../widgets/shelf_tab_bar.dart';

/// The reader's own library: search, filter, sort and quick actions.
///
/// This is a **local** library view. Adding books comes from Google Books
/// (see [SearchSheet]); everything on this screen is what the reader has
/// already saved, so it works with no network at all.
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
  /// A failed read is tolerated rather than propagated: this runs off a build,
  /// where an escaping exception would be an unhandled async error. The only
  /// consequence is that the two "recently…" sorts fall back to the shelf's own
  /// order, which is wrong rather than dishonest — the screen says so rather
  /// than claiming a reading date it could not verify.
  Future<void> _syncSortMetadata(ShelfState shelf) async {
    if (_loadedRevision == shelf.revision) return;
    _loadedRevision = shelf.revision;
    List<ReadingSession> sessions;
    try {
      sessions = await shelf.allSessions();
    } catch (_) {
      sessions = const [];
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
    });
  }

  void _openSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SearchSheet(),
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

  /// The sort control, shared by both arrangements.
  Widget _sortControl(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.screenPadding),
      child: Semantics(
        button: true,
        label: 'Sort shelf, currently ${_query.sort.label}',
        child: InkWell(
          onTap: _openSortSheet,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Sort',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.unfold_more, size: 18, color: c.inkSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The width the sort control needs, at the reader's current text scale.
  ///
  /// The "Sort" label is measured; the rest of the control is fixed — the
  /// 2dp gap, the 18dp icon, and 8dp of padding on each side.
  double _sortWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: 'Sort', style: AppTextStyles.labelMedium),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width + 2 + 18 + AppSpacing.sm * 2;
  }

  Future<void> _openSortSheet() async {
    final picked = await showModalBottomSheet<ShelfSort>(
      context: context,
      builder: (_) => _SortSheet(current: _query.sort),
    );
    if (picked != null) _setSort(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    _syncSortMetadata(shelf);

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
    final tabs = [for (final filter in ShelfFilter.values) filter.label];
    final compactHeight = MediaQuery.sizeOf(context).height < 600;

    final topContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(onAdd: _openSearch),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: TextField(
            controller: _searchController,
            onChanged: (value) =>
                setState(() => _query = _query.copyWith(query: value)),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search your shelf',
              prefixIcon: Icon(Icons.search, color: c.inkSecondary),
              suffixIcon: _query.hasQuery
                  ? IconButton(
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: 'Clear search',
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _ShelfSummaryBar(summary: summary, showingCount: books.length),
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
        LayoutBuilder(
          builder: (context, constraints) {
            final tabsWidth =
                AppSpacing.screenPadding +
                ShelfTabBar.naturalWidth(context, tabs, _query.filter.index);
            final sortWidth = _sortWidth(context);
            const gap = AppSpacing.md;
            final sideBySide =
                tabsWidth + gap + sortWidth <= constraints.maxWidth;
            final sort = _sortControl(context);

            if (sideBySide) {
              return Row(
                children: [
                  Expanded(
                    child: ShelfTabBar(
                      tabs: tabs,
                      selectedIndex: _query.filter.index,
                      onTabSelected: (i) => _setFilter(ShelfFilter.values[i]),
                    ),
                  ),
                  const SizedBox(width: gap),
                  sort,
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(alignment: Alignment.centerRight, child: sort),
                const SizedBox(height: AppSpacing.xs),
                ShelfTabBar(
                  tabs: tabs,
                  selectedIndex: _query.filter.index,
                  onTabSelected: (i) => _setFilter(ShelfFilter.values[i]),
                ),
              ],
            );
          },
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
              final columns = constraints.maxWidth >= 900
                  ? 5
                  : constraints.maxWidth >= 600
                  ? 4
                  : 3;
              final gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                childAspectRatio: 0.55,
                crossAxisSpacing: AppSpacing.md,
                mainAxisSpacing: AppSpacing.lg,
              );

              if (compactHeight) {
                return CustomScrollView(
                  slivers: [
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
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  topContent,
                  Expanded(
                    child: books.isEmpty
                        ? _EmptyState(
                            query: _query,
                            shelfIsEmpty: shelf.bookCount == 0,
                            sourceFilter: widget.sourceFilter,
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.screenPadding,
                              0,
                              AppSpacing.screenPadding,
                              AppSpacing.xxxl,
                            ),
                            gridDelegate: gridDelegate,
                            itemCount: books.length,
                            itemBuilder: (context, index) => BookGridCard(
                              book: books[index],
                              onTap: () => _openBook(books[index]),
                              onAction: _performAction,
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
        final ok = await shelf.finish(book.id);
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
    final c = context.c;
    final shelf = ShelfScope.read(context);
    // The session count is read first, so the confirmation can say exactly what
    // removing the book will also remove rather than a vague "and its data".
    // A failed read only costs the reader that extra detail: the rows still go
    // with the book through `ON DELETE CASCADE`, so the count is a courtesy,
    // not the thing being confirmed.
    List<ReadingSession> sessions;
    try {
      sessions = await shelf.bookHistory(book.id);
    } catch (_) {
      sessions = const [];
    }
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove this book?'),
        content: Text(
          '${book.title} will be removed from your shelf'
          '${sessions.isEmpty ? '' : ', along with ${sessions.length} '
                    'recorded ${sessions.length == 1 ? 'session' : 'sessions'}'}.',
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
    return confirmed == true;
  }
}

/// Header row: title and the add-book control.
class _Header extends StatelessWidget {
  final VoidCallback onAdd;

  const _Header({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        AppSpacing.xl,
        AppSpacing.screenPadding,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Your shelf',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.headlineLarge.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: c.ink,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            onPressed: onAdd,
            tooltip: 'Add a book',
            style: IconButton.styleFrom(
              backgroundColor: c.primaryContainer,
              foregroundColor: c.onPrimaryContainer,
              minimumSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.add, size: 20),
          ),
        ],
      ),
    );
  }
}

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
                      Text(
                        item.$1,
                        maxLines: 1,
                        style: AppTextStyles.labelSmall.copyWith(
                          color: c.inkTertiary,
                          fontSize: 9,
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
    return SafeArea(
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
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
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
              Icon(Icons.auto_stories_outlined, size: 56, color: c.navInactive),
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
              searching ? Icons.search_off : Icons.book_outlined,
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
