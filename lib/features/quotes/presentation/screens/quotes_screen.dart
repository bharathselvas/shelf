import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/images/artwork_backdrop.dart';
import '../../../../core/platform/share_origin.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book_extras.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../../../shared/presentation/widgets/load_failure.dart';
import '../share/quote_card_renderer.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_dialogs.dart';
import '../../../../core/widgets/shelf_segmented.dart';

/// A library-wide home for the lines a reader wants to keep.
///
/// Quotes stay in SQLite. Book quotes retain their source; personal quotes are
/// separate reader-created entries.
class QuotesScreen extends StatefulWidget {
  const QuotesScreen({super.key, @visibleForTesting this.shuffleSeed});

  /// Fixes the first shuffle order, so screenshots are reproducible.
  final int? shuffleSeed;

  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  late Future<List<_SavedQuote>> _quotes;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _seenRevision = -1;
  late int _shuffleSeed = widget.shuffleSeed ?? Random().nextInt(1 << 32);
  _QuoteArrangement _arrangement = _QuoteArrangement.byBook;
  _QuoteSort _sort = _QuoteSort.alpha;
  bool _ascending = true;
  bool _favoritesOnly = false;
  bool _searchOpen = false;
  String? _selectedBookKey;

  @override
  void initState() {
    super.initState();
    _quotes = _load();
  }

  Future<List<_SavedQuote>> _load() async {
    final shelf = ShelfScope.read(context);
    // Two reads for the whole collection, rather than four per book.
    final results = await Future.wait([
      shelf.allQuotes(),
      shelf.allPersonalQuotes(),
    ]);
    final bookQuotes = results[0] as List<Quote>;
    final personalQuotes = results[1] as List<PersonalQuote>;
    return [
      for (final quote in bookQuotes)
        if (shelf.bookById(quote.bookId) case final book?)
          _SavedQuote.fromBook(book, quote),
      ...personalQuotes.map(_SavedQuote.fromPersonal),
    ];
  }

  void _reload() {
    setState(() {
      _quotes = _load();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    if (_searchOpen) {
      setState(() {
        _searchOpen = false;
        _searchController.clear();
      });
      _searchFocusNode.unfocus();
      return;
    }

    setState(() => _searchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    if (_seenRevision != shelf.revision) {
      _seenRevision = shelf.revision;
      _quotes = _load();
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: FutureBuilder<List<_SavedQuote>>(
          future: _quotes,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return LoadFailure(
                message: 'Your saved quotes could not be loaded.',
                onRetry: _reload,
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator.adaptive());
            }

            final query = _searchController.text.trim().toLowerCase();
            final allQuotes = snapshot.data!;
            final matches = allQuotes.where((quote) {
              if (query.isEmpty) return true;
              // The name shown on the card, so a signed personal quote is
              // found by its author just as a book quote is.
              final author =
                  quote.book?.author ??
                  shelf.authorForPersonalQuote(quote.quote.id);
              return quote.quote.text.toLowerCase().contains(query) ||
                  (quote.book?.title.toLowerCase().contains(query) ?? false) ||
                  author.toLowerCase().contains(query);
            });
            final matchingQuotes = _favoritesOnly
                ? matches.where((quote) => quote.isFavorite).toList()
                : matches.toList();
            if (_arrangement == _QuoteArrangement.shuffle) {
              matchingQuotes.shuffle(Random(_shuffleSeed));
            } else {
              matchingQuotes.sort(
                _ordered(_sort == _QuoteSort.alpha ? _byText : _byDate),
              );
            }
            // Personal keeps its place even when empty, unless only favorites
            // are shown.
            final groups = _quoteGroups(
              matchingQuotes,
              keepPersonal: !_favoritesOnly,
            );
            _QuoteGroup? selectedGroup;
            if (_selectedBookKey != null) {
              for (final group in _quoteGroups(allQuotes, keepPersonal: true)) {
                if (group.key == _selectedBookKey) {
                  selectedGroup = group;
                  break;
                }
              }
            }
            final selectedGroupKey = selectedGroup?.key;
            final quotes = selectedGroupKey == null
                ? matchingQuotes
                : matchingQuotes
                      .where(
                        (quote) =>
                            (quote.book?.id ?? 'personal') == selectedGroupKey,
                      )
                      .toList();

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xxl,
                    AppSpacing.screenPadding,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CollectionHeader(
                          count: quotes.length,
                          selectedGroup: selectedGroup,
                          favoritesOnly: _favoritesOnly,
                          searchQuery: query,
                          searchOpen: _searchOpen,
                          onBackToBooks: selectedGroup == null
                              ? null
                              : () => setState(() => _selectedBookKey = null),
                          onToggleFavorites: () =>
                              setState(() => _favoritesOnly = !_favoritesOnly),
                          onToggleSearch: _toggleSearch,
                          onSort: _chooseSort,
                          onAddPersonal: _addPersonalQuote,
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeInOut,
                          alignment: Alignment.topCenter,
                          child: _searchOpen
                              ? Padding(
                                  padding: const EdgeInsets.only(
                                    top: AppSpacing.md,
                                  ),
                                  child: TextField(
                                    controller: _searchController,
                                    focusNode: _searchFocusNode,
                                    onChanged: (_) => setState(() {}),
                                    textInputAction: TextInputAction.search,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Search quotes, books or authors',
                                      prefixIcon: Icon(
                                        AppIcons.search,
                                        color: context.c.inkSecondary,
                                      ),
                                      suffixIcon: _searchController.text.isEmpty
                                          ? null
                                          : IconButton(
                                              onPressed: () {
                                                _searchController.clear();
                                                setState(() {});
                                                _searchFocusNode.requestFocus();
                                              },
                                              tooltip: 'Clear search',
                                              icon: const Icon(AppIcons.xmark),
                                            ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        // Inside Personal or a book the tabs have no job; Back
                        // returns to them.
                        if (selectedGroup == null) ...[
                          const SizedBox(height: AppSpacing.md),
                          _QuoteArrangementToggle(
                            selected: _arrangement,
                            onChanged: (arrangement) => setState(() {
                              _arrangement = arrangement;
                              if (arrangement == _QuoteArrangement.shuffle) {
                                _shuffleSeed = Random().nextInt(1 << 32);
                              }
                            }),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                      ],
                    ),
                  ),
                ),
                if (quotes.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenPadding,
                      ),
                      child: query.isNotEmpty
                          ? _NoQuoteMatches(
                              onClear: () {
                                _searchController.clear();
                                setState(() {});
                              },
                            )
                          : _EmptyQuotes(onCreate: _addPersonalQuote),
                    ),
                  )
                // A search answers with the lines themselves, not covers.
                else if (_arrangement == _QuoteArrangement.byBook &&
                    selectedGroup == null &&
                    query.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenPadding,
                      0,
                      AppSpacing.screenPadding,
                      AppSpacing.xxxl,
                    ),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        // Each cover fills its column at a book's 2:3, and
                        // the row is that tall plus the three lines of
                        // text under it at the reader's text size.
                        const columns = 3;
                        const gap = AppSpacing.md;
                        final cellWidth =
                            (constraints.crossAxisExtent -
                                gap * (columns - 1)) /
                            columns;
                        final scaler = MediaQuery.textScalerOf(context);
                        final text =
                            scaler.scale(AppTextStyles.labelMedium.fontSize!) *
                                1.4 +
                            scaler.scale(AppTextStyles.caption.fontSize!) *
                                1.3 *
                                2 +
                            AppSpacing.sm +
                            AppSpacing.xs;
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisExtent: cellWidth * 1.5 + text,
                                crossAxisSpacing: gap,
                                mainAxisSpacing: AppSpacing.lg,
                              ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) => _QuoteBookCollectionCard(
                              group: groups[index],
                              onTap: () => setState(
                                () => _selectedBookKey = groups[index].key,
                              ),
                            ),
                            childCount: groups.length,
                          ),
                        );
                      },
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
                    sliver: SliverList.separated(
                      itemCount: quotes.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (_, index) => _quoteCard(
                        quotes[index],
                        // Inside Personal, a signed quote still shows its author.
                        showBook:
                            selectedGroup == null ||
                            (quotes[index].personal != null &&
                                shelf
                                    .authorForPersonalQuote(
                                      quotes[index].quote.id,
                                    )
                                    .isNotEmpty),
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

  List<_QuoteGroup> _quoteGroups(
    List<_SavedQuote> quotes, {
    required bool keepPersonal,
  }) {
    final groups = <String, List<_SavedQuote>>{};
    for (final quote in quotes) {
      final key = quote.book?.id ?? 'personal';
      groups.putIfAbsent(key, () => []).add(quote);
    }
    if (keepPersonal) groups.putIfAbsent('personal', () => []);
    String title(String key) => groups[key]!.first.book!.title.toLowerCase();
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == 'personal') return -1;
        if (b == 'personal') return 1;
        return title(a).compareTo(title(b));
      });
    return [
      for (final key in keys) _QuoteGroup(key: key, quotes: groups[key]!),
    ];
  }

  int _byText(_SavedQuote a, _SavedQuote b) =>
      a.quote.text.toLowerCase().compareTo(b.quote.text.toLowerCase());

  int _byDate(_SavedQuote a, _SavedQuote b) {
    final byDate = a.quote.createdAt.compareTo(b.quote.createdAt);
    return byDate != 0 ? byDate : _byText(a, b);
  }

  Comparator<_SavedQuote> _ordered(Comparator<_SavedQuote> compare) =>
      _ascending ? compare : (a, b) => compare(b, a);

  Future<void> _chooseSort() async {
    final chosen = await showShelfActions<_QuoteSort>(
      context,
      title: 'Sort quotes',
      message: 'Choose the current order again to reverse it.',
      actions: [
        for (final sort in _QuoteSort.values)
          ShelfAction(
            sort,
            sort == _sort
                ? '${sort.label} ${_ascending ? '↑' : '↓'}'
                : sort.label,
          ),
      ],
    );
    if (chosen == null || !mounted) return;
    Haptics.selection();
    setState(() {
      _ascending = chosen != _sort || !_ascending;
      _sort = chosen;
    });
  }

  Widget _quoteCard(_SavedQuote quote, {required bool showBook}) =>
      _QuoteLibraryCard(
        saved: quote,
        showBook: showBook,
        onTap: () => _openQuote(quote),
        onFavorite: () => _toggleFavorite(quote),
        onEdit: () => _editQuote(quote),
        onDelete: () => _deleteQuote(quote),
      );

  Future<void> _addPersonalQuote() async {
    final created = await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (_) => const _PersonalQuoteSheet(),
    );
    if (created == true) _reload();
  }

  Future<void> _toggleFavorite(_SavedQuote saved) async {
    final shelf = ShelfScope.read(context);
    final ok = await shelf.setQuoteFavorite(
      id: saved.quote.id,
      isFavorite: !saved.isFavorite,
    );
    if (!mounted) return;
    if (ok) {
      _reload();
    } else {
      _showMessage(
        shelf.lastFailureMessage ?? 'The favorite could not be updated.',
      );
    }
  }

  Future<void> _editQuote(_SavedQuote saved) async {
    final edited = await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (_) => _QuoteEditorSheet(saved: saved),
    );
    if (edited == true) _reload();
  }

  Future<void> _deleteQuote(_SavedQuote saved) async {
    final personal = saved.personal != null;
    final confirmed = await showShelfConfirm(
      context,
      title: personal ? 'Delete personal quote?' : 'Delete saved quote?',
      message: 'This removes the quote from your collection.',
      confirmLabel: 'Delete',
    );
    if (confirmed != true || !mounted) return;
    final shelf = ShelfScope.read(context);
    final ok = personal
        ? await shelf.deletePersonalQuote(saved.quote.id)
        : await shelf.deleteQuote(saved.quote.id);
    if (!mounted) return;
    if (ok) {
      _reload();
    } else {
      _showMessage(
        shelf.lastFailureMessage ?? 'The quote could not be deleted.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openQuote(_SavedQuote quote) async {
    await showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.96,
        child: _QuoteStudioSheet(saved: quote),
      ),
    );
  }
}

/// Opens the share sheet for one quote — from Home's quote of the day, say.
/// [book] is null for a personal quote.
Future<void> showQuoteShareSheet(
  BuildContext context, {
  required Quote quote,
  ShelfBook? book,
}) {
  final saved = book == null
      ? _SavedQuote.fromPersonal(
          PersonalQuote(
            id: quote.id,
            text: quote.text,
            isFavorite: quote.isFavorite,
            createdAt: quote.createdAt,
            updatedAt: quote.updatedAt,
          ),
        )
      : _SavedQuote.fromBook(book, quote);
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.96,
      child: _QuoteStudioSheet(saved: saved),
    ),
  );
}

/// The order of the quotes inside Personal or a book.
enum _QuoteSort {
  alpha('A–Z'),
  date('Date added');

  const _QuoteSort(this.label);

  final String label;
}

enum _QuoteArrangement {
  byBook('By book'),
  shuffle('Shuffle');

  const _QuoteArrangement(this.label);

  final String label;
}

class _QuoteArrangementToggle extends StatelessWidget {
  const _QuoteArrangementToggle({
    required this.selected,
    required this.onChanged,
  });

  final _QuoteArrangement selected;
  final ValueChanged<_QuoteArrangement> onChanged;

  @override
  Widget build(BuildContext context) {
    return ShelfSegmented<_QuoteArrangement>(
      values: _QuoteArrangement.values,
      proportional: false,
      selected: selected,
      onChanged: onChanged,
      labelOf: (arrangement) => arrangement.label,
    );
  }
}

class _SavedQuote {
  const _SavedQuote.fromBook(this.book, this.quote) : personal = null;

  _SavedQuote.fromPersonal(PersonalQuote personal)
    : book = null,
      personal = personal,
      quote = Quote(
        id: personal.id,
        bookId: 'personal',
        text: personal.text,
        isFavorite: personal.isFavorite,
        createdAt: personal.createdAt,
        updatedAt: personal.updatedAt,
      );

  final ShelfBook? book;
  final Quote quote;
  final PersonalQuote? personal;

  bool get isFavorite => personal?.isFavorite ?? quote.isFavorite;
}

class _QuoteGroup {
  const _QuoteGroup({required this.key, required this.quotes});

  final String key;
  final List<_SavedQuote> quotes;

  /// Null for Personal.
  ShelfBook? get book => quotes.isEmpty ? null : quotes.first.book;
}

class _CollectionHeader extends StatelessWidget {
  const _CollectionHeader({
    required this.count,
    required this.selectedGroup,
    required this.favoritesOnly,
    required this.searchQuery,
    required this.searchOpen,
    required this.onBackToBooks,
    required this.onToggleFavorites,
    required this.onToggleSearch,
    required this.onAddPersonal,
    required this.onSort,
  });

  final int count;
  final _QuoteGroup? selectedGroup;
  final bool favoritesOnly;
  final String searchQuery;
  final bool searchOpen;
  final VoidCallback? onBackToBooks;
  final VoidCallback onToggleFavorites;
  final VoidCallback onToggleSearch;
  final VoidCallback onAddPersonal;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Collected lines',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.displayLarge.copyWith(
                  color: c.ink,
                  fontSize: 24,
                ),
              ),
            ),
            IconButton(
              onPressed: onToggleFavorites,
              tooltip: favoritesOnly
                  ? 'Show all quotes'
                  : 'Show favorite quotes',
              icon: Icon(
                favoritesOnly ? AppIcons.heartFill : AppIcons.heart,
                color: favoritesOnly ? c.primary : c.inkSecondary,
              ),
            ),
            IconButton(
              onPressed: onToggleSearch,
              tooltip: searchOpen ? 'Close quote search' : 'Search quotes',
              icon: Icon(
                searchOpen ? AppIcons.xmark : AppIcons.search,
                color: searchOpen ? c.primary : c.inkSecondary,
              ),
            ),
            IconButton(
              onPressed: onAddPersonal,
              tooltip: 'Create a personal quote',
              icon: Icon(AppIcons.add, color: c.primary),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          searchQuery.isNotEmpty
              ? '$count ${count == 1 ? 'matching line' : 'matching lines'}'
              : count == 0
              ? favoritesOnly
                    ? 'No favorite lines yet.'
                    : 'Words worth keeping, gathered from your reading.'
              : '$count ${count == 1 ? 'line' : 'lines'}'
                    '${favoritesOnly ? ' saved as favorites' : ' collected'}.',
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
        if (selectedGroup != null) ...[
          const SizedBox(height: AppSpacing.lg),
          _SelectedQuoteGroupHeading(
            group: selectedGroup!,
            onBack: onBackToBooks!,
            onSort: onSort,
          ),
        ],
      ],
    );
  }
}

class _SelectedQuoteGroupHeading extends StatelessWidget {
  const _SelectedQuoteGroupHeading({
    required this.group,
    required this.onBack,
    required this.onSort,
  });

  final _QuoteGroup group;
  final VoidCallback onBack;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = group.book;
    return Row(
      children: [
        IconButton(
          onPressed: onBack,
          tooltip: 'Back to books',
          icon: const Icon(AppIcons.back),
        ),
        if (book != null) ...[
          SizedBox(
            width: 40,
            height: 54,
            child: BookCoverWidget(book: book.book, width: 40, height: 54),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium.copyWith(color: c.ink),
                ),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
                ),
              ],
            ),
          ),
        ] else ...[
          Icon(AppIcons.squarePencil, color: c.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Personal quotes',
              style: AppTextStyles.titleMedium.copyWith(color: c.ink),
            ),
          ),
        ],
        IconButton(
          onPressed: onSort,
          tooltip: 'Sort quotes',
          icon: Icon(AppIcons.chevronUpChevronDown, color: context.c.primary),
        ),
      ],
    );
  }
}

class _QuoteBookCollectionCard extends StatelessWidget {
  const _QuoteBookCollectionCard({required this.group, required this.onTap});

  final _QuoteGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = group.book;
    final label = book == null ? 'Personal' : '${book.title} by ${book.author}';
    return Semantics(
      button: true,
      label:
          '$label, ${group.quotes.length} '
          '${group.quotes.length == 1 ? 'quote' : 'quotes'}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // The personal collection is drawn as a book of its own:
                  // the same shape and corners as the covers beside it.
                  book == null
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: c.coverPalette.first,
                            ),
                            borderRadius: BorderRadius.circular(AppRadii.cover),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                AppIcons.squarePencil,
                                size: 34,
                                color: c.coverFallbackInk,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'Personal',
                                textScaler: TextScaler.noScaling,
                                style: AppTextStyles.labelMedium.copyWith(
                                  color: c.coverFallbackInkMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        )
                      : BookCoverWidget(book: book.book),
                  PositionedDirectional(
                    top: AppSpacing.xs,
                    end: AppSpacing.xs,
                    child: ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.artworkScrim.last,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AppIcons.quoteBubbleFill,
                                size: 11,
                                color: c.onArtwork,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${group.quotes.length}',
                                style: AppTextStyles.labelSmall.copyWith(
                                  color: c.onArtwork,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              book?.title ?? 'Personal',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelMedium.copyWith(
                color: c.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              book?.author ??
                  (ShelfScope.of(context).personalQuoteAuthor.isEmpty
                      ? 'Your own lines'
                      : ShelfScope.of(context).personalQuoteAuthor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${group.quotes.length} '
              '${group.quotes.length == 1 ? 'quote' : 'quotes'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyQuotes extends StatelessWidget {
  const _EmptyQuotes({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Semantics(
        container: true,
        label: 'No saved quotes',
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            color: c.cardMuted,
            borderRadius: BorderRadius.circular(AppRadii.lg),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.quoteBubbleFill, size: 32, color: c.primary),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Save a line worth returning to',
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Add a quote from a book or write a personal quote of your own.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: onCreate,
                icon: const Icon(AppIcons.add),
                label: const Text('Add personal quote'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoQuoteMatches extends StatelessWidget {
  const _NoQuoteMatches({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.search, size: 32, color: c.inkTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No quotes match your search.',
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              onPressed: onClear,
              child: const Text('Clear search'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuoteLibraryCard extends StatelessWidget {
  const _QuoteLibraryCard({
    required this.saved,
    required this.showBook,
    required this.onTap,
    required this.onFavorite,
    required this.onEdit,
    required this.onDelete,
  });

  final _SavedQuote saved;
  final bool showBook;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = saved.book;
    // The book's own colour as a rule down the left edge, so a shuffled
    // stream still reads as quotes from different books at a glance.
    final accent = book == null ? c.primary : c.coverColorsFor(book.id).first;
    return Semantics(
      button: true,
      label: book == null
          ? 'Personal quote'
          : 'Quote from ${book.title} by ${book.author}',
      child: Material(
        color: c.sheet,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: SizedBox(
                  width: AppSpacing.xs,
                  child: ColoredBox(color: accent),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.cardPadding + AppSpacing.xs,
                  AppSpacing.cardPadding,
                  AppSpacing.cardPadding,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      saved.quote.text.trim(),
                      style: AppTextStyles.headlineMedium.copyWith(
                        color: c.ink,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        if (showBook) ...[
                          _QuoteSource(saved: saved),
                          const Spacer(),
                        ],
                        if (showBook &&
                            book != null &&
                            saved.quote.page != null)
                          Text(
                            'p. ${saved.quote.page}',
                            style: AppTextStyles.caption.copyWith(
                              color: c.inkTertiary,
                            ),
                          ),
                        IconButton(
                          onPressed: onFavorite,
                          tooltip: saved.isFavorite
                              ? 'Remove from favorites'
                              : 'Add to favorites',
                          icon: Icon(
                            saved.isFavorite
                                ? AppIcons.heartFill
                                : AppIcons.heart,
                            color: saved.isFavorite ? c.primary : c.inkTertiary,
                          ),
                        ),
                        ShelfMoreButton<String>(
                          tooltip: saved.personal == null
                              ? 'Saved quote actions'
                              : 'Personal quote actions',
                          size: 22,
                          color: c.inkSecondary,
                          onSelected: (action) {
                            if (action == 'edit') {
                              onEdit();
                            } else {
                              onDelete();
                            }
                          },
                          actions: () => const [
                            ShelfAction('edit', 'Edit quote'),
                            ShelfAction(
                              'delete',
                              'Delete quote',
                              destructive: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (!showBook && book != null && saved.quote.page != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Page ${saved.quote.page}',
                          style: AppTextStyles.caption.copyWith(
                            color: c.inkTertiary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuoteSource extends StatelessWidget {
  const _QuoteSource({required this.saved});

  final _SavedQuote saved;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = saved.book;
    if (book == null) {
      return Expanded(
        child: Row(
          children: [
            Icon(AppIcons.squarePencil, color: c.primary, size: 18),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                ShelfScope.of(context)
                        .authorForPersonalQuote(saved.quote.id)
                        .isEmpty
                    ? 'Personal'
                    : ShelfScope.of(context)
                          .authorForPersonalQuote(saved.quote.id),
                style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
              ),
            ),
          ],
        ),
      );
    }
    return Expanded(
      child: Row(
        children: [
          SizedBox(
            width: 28,
            height: 38,
            child: BookCoverWidget(book: book.book, width: 28, height: 38),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMedium.copyWith(color: c.ink),
                ),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonalQuoteSheet extends StatefulWidget {
  const _PersonalQuoteSheet();

  @override
  State<_PersonalQuoteSheet> createState() => _PersonalQuoteSheetState();
}

class _PersonalQuoteSheetState extends State<_PersonalQuoteSheet> {
  final _controller = TextEditingController();
  final _author = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    _author.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final shelf = ShelfScope.read(context);
    setState(() => _saving = true);
    final ok = await shelf.addPersonalQuote(
      text: _controller.text,
      author: _author.text,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shelf.lastFailureMessage ??
                'The personal quote could not be saved.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultAuthor = ShelfScope.of(context).personalQuoteAuthor;
    final c = context.c;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Personal quote',
                style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _controller,
                autofocus: true,
                minLines: 3,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Write a line you want to keep',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _author,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                maxLength: ShelfState.personalQuoteAuthorMaxLength,
                decoration: InputDecoration(
                  labelText: 'Author (optional)',
                  hintText: defaultAuthor.isEmpty ? null : defaultAuthor,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save to Personal'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuoteEditorSheet extends StatefulWidget {
  const _QuoteEditorSheet({required this.saved});

  final _SavedQuote saved;

  @override
  State<_QuoteEditorSheet> createState() => _QuoteEditorSheetState();
}

class _QuoteEditorSheetState extends State<_QuoteEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _textController;
  late final TextEditingController _pageController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.saved.quote.text);
    _pageController = TextEditingController(
      text: widget.saved.quote.page?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final shelf = ShelfScope.read(context);
    final pageText = _pageController.text.trim();
    final page = pageText.isEmpty ? null : int.parse(pageText);
    final personal = widget.saved.personal != null;
    final ok = personal
        ? await shelf.updatePersonalQuote(
            id: widget.saved.quote.id,
            text: _textController.text,
          )
        : await shelf.updateQuote(
            id: widget.saved.quote.id,
            text: _textController.text,
            page: page,
          );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shelf.lastFailureMessage ?? 'The quote could not be updated.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = widget.saved.book;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Edit quote',
                  style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _textController,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Quote'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a quote.'
                      : null,
                ),
                if (book != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _pageController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Page (optional)',
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return null;
                      final page = int.tryParse(text);
                      if (page == null) return 'Enter a valid page number.';
                      final totalPages = book.totalPages;
                      if (totalPages != null && page > totalPages) {
                        return 'Page must be $totalPages or less.';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save changes'),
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

/// The share sheet: the quote drawn as a picture (see [QuoteCardRenderer]),
/// a choice of story or card, and the ways to send it.
///
/// The preview is the rendered bitmap itself, so Save and Share write exactly
/// the pixels the reader is looking at.
class _QuoteStudioSheet extends StatefulWidget {
  const _QuoteStudioSheet({required this.saved});

  final _SavedQuote saved;

  @override
  State<_QuoteStudioSheet> createState() => _QuoteStudioSheetState();
}

class _QuoteStudioSheetState extends State<_QuoteStudioSheet> {
  static const _gallery = MethodChannel('app.shelf/gallery');

  // The owner chose the card alone; the story layout is not offered.
  static const QuoteCardLayout _layout = QuoteCardLayout.card;
  late bool _showMark = ShelfScope.read(context).quoteCardShowMark;

  /// The mesh behind the card, or null for the book's own cover colours.
  List<Color>? _mesh;
  ui.Image? _image;
  int _renderToken = 0;
  bool _renderFailed = false;
  bool _exporting = false;
  bool _copied = false;
  String? _actionMessage;

  QuoteCardContent get _content {
    final saved = widget.saved;
    final book = saved.book;
    return QuoteCardContent(
      text: saved.quote.text,
      seed: book?.id ?? 'personal',
      title: book?.title,
      // One name signs every personal quote; the reader sets it here.
      author:
          book?.author ??
          ShelfScope.read(context).authorForPersonalQuote(saved.quote.id),
      page: saved.quote.page,
      coverUrl: book?.book.coverUrl ?? '',
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_image == null && _renderToken == 0) unawaited(_render());
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _render() async {
    final token = ++_renderToken;
    final colors = context.c;
    try {
      final image = await QuoteCardRenderer.render(
        _content,
        layout: _layout,
        showMark: _showMark,
        colors: colors,
        mesh: _mesh,
      );
      if (!mounted || token != _renderToken) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
        _renderFailed = false;
      });
    } catch (_) {
      if (mounted && token == _renderToken) {
        setState(() => _renderFailed = true);
      }
    }
  }

  void _setMesh(List<Color>? mesh) {
    if (mesh == _mesh) return;
    Haptics.selection();
    setState(() => _mesh = mesh);
    unawaited(_render());
  }

  void _setMark(bool value) {
    setState(() => _showMark = value);
    unawaited(ShelfScope.read(context).setQuoteCardShowMark(value));
    unawaited(_render());
  }

  Future<void> _editAuthor() async {
    final shelf = ShelfScope.read(context);
    final id = widget.saved.quote.id;
    final entered = await showDialog<(String, bool)>(
      context: context,
      builder: (_) => _AuthorDialog(initial: shelf.authorForPersonalQuote(id)),
    );
    if (entered == null || !mounted) return;
    final (name, forAll) = entered;
    // This quote always keeps the name typed for it; "for all" also makes it
    // the default for quotes that have no name of their own.
    var ok = await shelf.setPersonalQuoteAuthorFor(id, name);
    if (ok && forAll) ok = await shelf.setPersonalQuoteAuthor(name);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _copied = false;
        _actionMessage = 'The author name could not be saved.';
      });
      return;
    }
    setState(() {});
    unawaited(_render());
  }

  Future<void> _export({required bool toGallery, Rect? origin}) async {
    final image = _image;
    if (_exporting || image == null) return;
    setState(() => _exporting = true);
    // The gallery channel is implemented natively on Android only. On iOS the
    // share sheet's own "Save Image" action is the platform way to save a
    // picture, and it needs no photo-library permission from Shelf.
    final viaGallery = toGallery && Platform.isAndroid;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('The quote image could not be made.');
      final bytes = data.buffer.asUint8List();
      if (viaGallery) {
        await _gallery.invokeMethod<String>('saveImage', {
          'bytes': bytes,
          'fileName': 'shelf-quote-${widget.saved.quote.id}.png',
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Quote image saved to Gallery.')),
          );
        }
      } else {
        final directory = await getTemporaryDirectory();
        final file = File(
          '${directory.path}/shelf-quote-${widget.saved.quote.id}.png',
        );
        await file.writeAsBytes(bytes, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path)],
            text: widget.saved.book == null
                ? 'A personal quote'
                : 'A saved quote from ${widget.saved.book!.title}',
            sharePositionOrigin: origin,
          ),
        );
      }
    } catch (_) {
      // Raw platform exceptions are not reader-facing copy.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              viaGallery
                  ? 'Could not save the image to Gallery. Please try again.'
                  : 'Could not prepare that quote image. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _copyText() async {
    final saved = widget.saved;
    final book = saved.book;
    final attribution = book == null
        ? 'Personal quote'
        : '${book.title}, ${book.author}'
              '${saved.quote.page == null ? '' : ', p. ${saved.quote.page}'}';
    try {
      await Clipboard.setData(
        ClipboardData(text: '“${saved.quote.text.trim()}”\n$attribution'),
      );
      if (!mounted) return;
      Haptics.selection();
      setState(() {
        _copied = true;
        _actionMessage = 'Quote copied';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _copied = false;
        _actionMessage = 'Could not copy the quote: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final image = _image;
    final ready = image != null && !_exporting;
    return SafeArea(
      top: false,
      child: Material(
        color: c.sheet,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.xxl),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: 36,
              height: AppSpacing.xs,
              decoration: BoxDecoration(
                color: c.inkTertiary,
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.sm,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Share quote',
                      style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Close share quote',
                    icon: const Icon(AppIcons.xmark),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.sm,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // The preview keeps a readable size at any text
                        // scale: the sheet scrolls rather than shrinking it.
                        const maxWidth = 360.0;
                        return Center(
                          child: SizedBox(
                            width: min(constraints.maxWidth, maxWidth),
                            child: Semantics(
                              label: 'Share image preview',
                              image: true,
                              child: _renderFailed
                                  ? Text(
                                      'The quote image could not be drawn.',
                                      textAlign: TextAlign.center,
                                      style: AppTextStyles.bodySmall.copyWith(
                                        color: c.danger,
                                      ),
                                    )
                                  : AspectRatio(
                                      aspectRatio: image == null
                                          ? 1
                                          : image.width / image.height,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            AppRadii.xl,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: c.artworkScrim.last,
                                              blurRadius: 24,
                                              offset: const Offset(0, 10),
                                            ),
                                          ],
                                        ),
                                        child: image == null
                                            // A still placeholder in the book's colours
                                            // while the card is drawn — no spinner,
                                            // since drawing takes a moment at most.
                                            ? ArtworkBackdrop(
                                                coverUrl: _content.coverUrl,
                                                seed: _content.seed,
                                                borderRadius: AppRadii.xl,
                                              )
                                            : ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadii.xl,
                                                    ),
                                                child: RawImage(
                                                  image: image,
                                                  fit: BoxFit.contain,
                                                  filterQuality:
                                                      FilterQuality.medium,
                                                ),
                                              ),
                                      ),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'BACKGROUND',
                        style: AppTextStyles.sectionHeader.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 52,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _BackgroundSwatch(
                            label: widget.saved.book == null
                                ? 'Shelf colours'
                                : 'Cover colours',
                            colors: c.coverColorsFor(_content.seed),
                            selected: _mesh == null,
                            onTap: () => _setMesh(null),
                          ),
                          for (final (name, colors) in c.quoteMeshes)
                            _BackgroundSwatch(
                              label: name,
                              colors: colors,
                              selected: identical(_mesh, colors),
                              onTap: () => _setMesh(colors),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (widget.saved.book == null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Author',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: c.ink,
                          ),
                        ),
                        subtitle: Text(
                          ShelfScope.of(context)
                                  .authorForPersonalQuote(widget.saved.quote.id)
                                  .isEmpty
                              ? 'Add a name for this quote'
                              : ShelfScope.of(
                                  context,
                                ).authorForPersonalQuote(widget.saved.quote.id),
                          style: AppTextStyles.bodySmall.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                        trailing: Icon(
                          AppIcons.pencil,
                          size: 18,
                          color: c.primary,
                        ),
                        onTap: _editAuthor,
                      ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Show Shelf mark',
                        style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                      ),
                      value: _showMark,
                      onChanged: _setMark,
                    ),
                    if (_actionMessage != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _actionMessage!,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: _copied ? c.success : c.danger,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Builder(
                    builder: (anchor) => _RoundAction(
                      icon: AppIcons.arrowDownToLine,
                      tooltip: 'Save to gallery',
                      onTap: ready
                          ? () => _export(
                              toGallery: true,
                              origin: shareOriginOf(anchor),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _RoundAction(
                    icon: _copied ? AppIcons.checkmark : AppIcons.docOnDoc,
                    tooltip: _copied ? 'Quote copied' : 'Copy quote text',
                    onTap: _copyText,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: Builder(
                        builder: (anchor) => FilledButton.icon(
                          onPressed: ready
                              ? () => _export(
                                  toGallery: false,
                                  origin: shareOriginOf(anchor),
                                )
                              : null,
                          icon: const Icon(AppIcons.share, size: 20),
                          label: Text(
                            _exporting ? 'Preparing…' : 'Share image',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      constraints: const BoxConstraints.tightFor(width: 52, height: 52),
      style: IconButton.styleFrom(
        foregroundColor: c.ink,
        shape: const CircleBorder(),
      ),
      icon: Icon(icon),
    );
  }
}

/// Asks for the one name that signs the reader's own quotes. Owns its text
/// controller, so it outlives the dialog's closing animation.
class _AuthorDialog extends StatefulWidget {
  const _AuthorDialog({required this.initial});
  final String initial;

  @override
  State<_AuthorDialog> createState() => _AuthorDialogState();
}

class _AuthorDialogState extends State<_AuthorDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  bool _forAll = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Author of this quote'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Saved with this quote only. Leave it empty to use your default '
          'name.',
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _controller,
          autofocus: true,
          maxLength: ShelfState.personalQuoteAuthorMaxLength,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Author name'),
          onSubmitted: (value) => Navigator.pop(context, (value, _forAll)),
        ),
        CheckboxListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _forAll,
          onChanged: (value) => setState(() => _forAll = value ?? false),
          title: const Text('Also make this my default name'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (_controller.text, _forAll)),
        child: const Text('Save'),
      ),
    ],
  );
}

/// One background choice: a circle showing its colours, ringed when chosen.
class _BackgroundSwatch extends StatelessWidget {
  const _BackgroundSwatch({
    required this.label,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final List<Color> colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label background',
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? c.primary : c.border,
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(colors: [...colors, colors.first]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
