import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book_extras.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../../../shared/presentation/widgets/load_failure.dart';

/// A library-wide home for the lines a reader wants to keep.
///
/// Quotes stay in SQLite. Book quotes retain their source; personal quotes are
/// separate reader-created entries.
class QuotesScreen extends StatefulWidget {
  const QuotesScreen({super.key});

  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  late Future<List<_SavedQuote>> _quotes;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _seenRevision = -1;
  int _shuffleSeed = Random().nextInt(1 << 32);
  _QuoteArrangement _arrangement = _QuoteArrangement.shuffle;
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
    final bookQuotes = await Future.wait(
      shelf.allBooks.map((book) async {
        final content = await shelf.bookContent(book.id);
        return content.quotes
            .map((quote) => _SavedQuote.fromBook(book, quote))
            .toList();
      }),
    );
    final personalQuotes =
        await shelf.quoteRepository?.allPersonalQuotes() ??
        const <PersonalQuote>[];
    return [
      ...bookQuotes.expand((group) => group),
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
              return const Center(child: CircularProgressIndicator());
            }

            final query = _searchController.text.trim().toLowerCase();
            final allQuotes = snapshot.data!;
            final matches = allQuotes.where((quote) {
              if (query.isEmpty) return true;
              return quote.quote.text.toLowerCase().contains(query) ||
                  (quote.book?.title.toLowerCase().contains(query) ?? false) ||
                  (quote.book?.author.toLowerCase().contains(query) ?? false);
            });
            final matchingQuotes = _favoritesOnly
                ? matches.where((quote) => quote.isFavorite).toList()
                : matches.toList();
            if (_arrangement == _QuoteArrangement.shuffle) {
              matchingQuotes.shuffle(Random(_shuffleSeed));
            } else {
              matchingQuotes.sort(_byBook);
            }
            final groups = _quoteGroups(matchingQuotes);
            _QuoteGroup? selectedGroup;
            if (_selectedBookKey != null) {
              for (final group in _quoteGroups(allQuotes)) {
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
                    AppSpacing.xxxl,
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
                                      hintText: 'Search quotes or books',
                                      prefixIcon: Icon(
                                        Icons.search_rounded,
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
                                              icon: const Icon(Icons.close),
                                            ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _QuoteArrangementToggle(
                          selected: _arrangement,
                          onChanged: (arrangement) => setState(() {
                            _arrangement = arrangement;
                            _selectedBookKey = null;
                            if (arrangement == _QuoteArrangement.shuffle) {
                              _shuffleSeed = Random().nextInt(1 << 32);
                            }
                          }),
                        ),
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
                else if (_arrangement == _QuoteArrangement.byBook &&
                    selectedGroup == null)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screenPadding,
                      0,
                      AppSpacing.screenPadding,
                      AppSpacing.xxxl,
                    ),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 0.62,
                            crossAxisSpacing: AppSpacing.sm,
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
                        showBook: _arrangement == _QuoteArrangement.shuffle,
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

  List<_QuoteGroup> _quoteGroups(List<_SavedQuote> quotes) {
    final groups = <String, List<_SavedQuote>>{};
    for (final quote in quotes) {
      final key = quote.book?.id ?? 'personal';
      groups.putIfAbsent(key, () => []).add(quote);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == 'personal') return 1;
        if (b == 'personal') return -1;
        return groups[a]!.first.book!.title.compareTo(
          groups[b]!.first.book!.title,
        );
      });
    return [
      for (final key in keys) _QuoteGroup(key: key, quotes: groups[key]!),
    ];
  }

  int _byBook(_SavedQuote a, _SavedQuote b) {
    final titleA = a.book?.title ?? 'Personal';
    final titleB = b.book?.title ?? 'Personal';
    final byTitle = titleA.compareTo(titleB);
    return byTitle != 0 ? byTitle : a.quote.text.compareTo(b.quote.text);
  }

  Widget _quoteCard(_SavedQuote quote, {required bool showBook}) =>
      _QuoteLibraryCard(
        saved: quote,
        showBook: showBook,
        onTap: () => _openQuote(quote),
        onFavorite: () => _toggleFavorite(quote),
        onDelete: quote.personal == null
            ? null
            : () => _deletePersonalQuote(quote),
      );

  Future<void> _addPersonalQuote() async {
    final created = await showModalBottomSheet<bool>(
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

  Future<void> _deletePersonalQuote(_SavedQuote saved) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete personal quote?'),
        content: const Text('This removes the quote from your collection.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final shelf = ShelfScope.read(context);
    final ok = await shelf.deletePersonalQuote(saved.quote.id);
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
      context: context,
      isScrollControlled: true,
      builder: (_) => _QuoteStudioSheet(saved: quote),
    );
  }
}

enum _QuoteArrangement {
  shuffle('Shuffle'),
  byBook('By book');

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
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: c.cardMuted,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          for (final arrangement in _QuoteArrangement.values)
            Expanded(
              child: _ArrangementButton(
                arrangement: arrangement,
                selected: selected == arrangement,
                onPressed: () => onChanged(arrangement),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArrangementButton extends StatelessWidget {
  const _ArrangementButton({
    required this.arrangement,
    required this.selected,
    required this.onPressed,
  });

  final _QuoteArrangement arrangement;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final icon = arrangement == _QuoteArrangement.shuffle
        ? Icons.shuffle_rounded
        : Icons.menu_book_rounded;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          foregroundColor: selected ? c.onPrimaryContainer : c.inkSecondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          overlayColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: selected ? c.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  arrangement.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: selected ? c.onPrimaryContainer : c.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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

  _SavedQuote get first => quotes.first;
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
                favoritesOnly
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: favoritesOnly ? c.primary : c.inkSecondary,
              ),
            ),
            IconButton(
              onPressed: onToggleSearch,
              tooltip: searchOpen ? 'Close quote search' : 'Search quotes',
              icon: Icon(
                searchOpen ? Icons.close_rounded : Icons.search_rounded,
                color: searchOpen ? c.primary : c.inkSecondary,
              ),
            ),
            IconButton(
              onPressed: onAddPersonal,
              tooltip: 'Create a personal quote',
              icon: Icon(Icons.add_rounded, color: c.primary),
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
          ),
        ],
      ],
    );
  }
}

class _SelectedQuoteGroupHeading extends StatelessWidget {
  const _SelectedQuoteGroupHeading({required this.group, required this.onBack});

  final _QuoteGroup group;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = group.first.book;
    return Row(
      children: [
        IconButton(
          onPressed: onBack,
          tooltip: 'Back to books',
          icon: const Icon(Icons.arrow_back_rounded),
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
          Icon(Icons.edit_note_rounded, color: c.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Personal quotes',
              style: AppTextStyles.titleMedium.copyWith(color: c.ink),
            ),
          ),
        ],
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
    final book = group.first.book;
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
            Expanded(
              child: book == null
                  ? Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: c.coverPalette.first,
                        ),
                        borderRadius: BorderRadius.circular(AppRadii.lg),
                      ),
                      child: Icon(
                        Icons.edit_note_rounded,
                        size: 40,
                        color: c.coverFallbackInk,
                      ),
                    )
                  : BookCoverWidget(book: book.book),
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
              book?.author ?? 'Your own lines',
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
              Icon(Icons.format_quote_rounded, size: 32, color: c.primary),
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
                icon: const Icon(Icons.add_rounded),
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
            Icon(Icons.search_off_rounded, size: 32, color: c.inkTertiary),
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
    this.onDelete,
  });

  final _SavedQuote saved;
  final bool showBook;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = saved.book;
    return Semantics(
      button: true,
      label: book == null
          ? 'Personal quote'
          : 'Quote from ${book.title} by ${book.author}',
      child: Material(
        color: c.sheet,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.cardPadding),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '“${saved.quote.text}”',
                  style: AppTextStyles.headlineMedium.copyWith(
                    color: c.ink,
                    fontStyle: FontStyle.italic,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    if (showBook) ...[
                      _QuoteSource(saved: saved),
                      const Spacer(),
                    ],
                    if (showBook && book != null && saved.quote.page != null)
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
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: saved.isFavorite ? c.primary : c.inkTertiary,
                      ),
                    ),
                    if (onDelete != null)
                      PopupMenuButton<String>(
                        tooltip: 'Personal quote actions',
                        onSelected: (_) => onDelete!(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete personal quote'),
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
            Icon(Icons.edit_note_rounded, color: c.primary, size: 18),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Personal',
              style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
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
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final shelf = ShelfScope.read(context);
    setState(() => _saving = true);
    final ok = await shelf.addPersonalQuote(text: _controller.text);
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

enum _QuoteCardStyle {
  cover,
  paper,
  night,
  accent,
  blue,
  lavender,
  green,
  moss,
  rose,
  amber,
  slate,
}

enum _QuoteFontStyle { classic, clean, bold }

class _QuoteStudioSheet extends StatefulWidget {
  const _QuoteStudioSheet({required this.saved});

  final _SavedQuote saved;

  @override
  State<_QuoteStudioSheet> createState() => _QuoteStudioSheetState();
}

class _QuoteStudioSheetState extends State<_QuoteStudioSheet> {
  static const _gallery = MethodChannel('app.shelf/gallery');
  final _capture = ScreenshotController();
  _QuoteCardStyle _style = _QuoteCardStyle.cover;
  _QuoteFontStyle _font = _QuoteFontStyle.classic;
  bool _gradient = true;
  bool _exporting = false;

  Color _background(BuildContext context) {
    final c = context.c;
    return switch (_style) {
      _QuoteCardStyle.cover => _coverTone(c),
      _QuoteCardStyle.paper => c.sheet,
      _QuoteCardStyle.night => c.ink,
      _QuoteCardStyle.accent => c.primary,
      _QuoteCardStyle.blue => c.chartSecondary,
      _QuoteCardStyle.lavender => c.primaryContainer,
      _QuoteCardStyle.green => c.success,
      _QuoteCardStyle.moss => c.coverPalette[4].first,
      _QuoteCardStyle.rose => c.coverPalette[5].first,
      _QuoteCardStyle.amber => c.coverPalette[2].first,
      _QuoteCardStyle.slate => c.coverPalette[1].first,
    };
  }

  List<Color> _gradientColors(BuildContext context) {
    final background = _background(context);
    final muted = context.c.cardMuted;
    return [background, if (_gradient) Color.lerp(background, muted, 0.18)!];
  }

  Color _coverTone(ShelfColors colors) {
    final book = widget.saved.book;
    if (book == null) return colors.primary;
    var hash = 0;
    for (final unit in book.id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return colors.coverPalette[hash % colors.coverPalette.length].first;
  }

  TextStyle _quoteStyle(BuildContext context) {
    final base = AppTextStyles.headlineLarge;
    return switch (_font) {
      _QuoteFontStyle.classic => base.copyWith(
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w500,
      ),
      _QuoteFontStyle.clean => base.copyWith(
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.w400,
      ),
      _QuoteFontStyle.bold => base.copyWith(
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.w700,
      ),
    };
  }

  Future<void> _export({required bool toGallery}) async {
    setState(() => _exporting = true);
    try {
      final bytes = await _capture.capture(pixelRatio: 3);
      if (bytes == null) throw StateError('The quote image could not be made.');
      if (toGallery) {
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
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              toGallery
                  ? 'Could not save the image to Gallery: $error'
                  : 'Could not prepare that quote image: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final colors = <(String, _QuoteCardStyle, Color)>[
      ('Blue-purple', _QuoteCardStyle.accent, c.primary),
      ('Lavender', _QuoteCardStyle.lavender, c.primaryContainer),
      ('Blue', _QuoteCardStyle.blue, c.chartSecondary),
      ('Green', _QuoteCardStyle.green, c.success),
      ('Moss', _QuoteCardStyle.moss, c.coverPalette[4].first),
      ('Rose', _QuoteCardStyle.rose, c.coverPalette[5].first),
      ('Amber', _QuoteCardStyle.amber, c.coverPalette[2].first),
      ('Slate', _QuoteCardStyle.slate, c.coverPalette[1].first),
    ];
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Quote image',
                      style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close quote image editor',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'BACKGROUND',
                style: AppTextStyles.sectionHeader.copyWith(
                  color: c.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final style in [
                    _QuoteCardStyle.cover,
                    _QuoteCardStyle.paper,
                    _QuoteCardStyle.night,
                  ])
                    ChoiceChip(
                      label: Text(_styleName(style)),
                      selected: _style == style,
                      onSelected: (_) => setState(() => _style = style),
                    ),
                  for (final option in colors)
                    ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: option.$3,
                        radius: 8,
                      ),
                      label: Text(option.$1),
                      selected: _style == option.$2,
                      onSelected: (_) => setState(() => _style = option.$2),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Mild gradient',
                  style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                ),
                value: _gradient,
                onChanged: (value) => setState(() => _gradient = value),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'FONT STYLE',
                style: AppTextStyles.sectionHeader.copyWith(
                  color: c.inkSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final font in _QuoteFontStyle.values)
                    ChoiceChip(
                      label: Text(_fontName(font)),
                      selected: _font == font,
                      onSelected: (_) => setState(() => _font = font),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              Screenshot(
                controller: _capture,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: _ShareQuoteCard(
                    saved: widget.saved,
                    background: _background(context),
                    gradientColors: _gradientColors(context),
                    quoteStyle: _quoteStyle(context),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _exporting ? null : () => _export(toGallery: true),
                  icon: const Icon(Icons.save_alt_rounded),
                  label: Text(_exporting ? 'Saving…' : 'Save to Gallery'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _exporting
                      ? null
                      : () => _export(toGallery: false),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Share image'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Cover tone starts with a color from the book cover. Choose another background or font style above.',
                style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _styleName(_QuoteCardStyle style) => switch (style) {
    _QuoteCardStyle.cover => 'Cover tone',
    _QuoteCardStyle.paper => 'Paper',
    _QuoteCardStyle.night => 'Night',
    _QuoteCardStyle.accent => 'Blue-purple',
    _QuoteCardStyle.blue => 'Blue',
    _QuoteCardStyle.lavender => 'Lavender',
    _QuoteCardStyle.green => 'Green',
    _QuoteCardStyle.moss => 'Moss',
    _QuoteCardStyle.rose => 'Rose',
    _QuoteCardStyle.amber => 'Amber',
    _QuoteCardStyle.slate => 'Slate',
  };

  static String _fontName(_QuoteFontStyle style) => switch (style) {
    _QuoteFontStyle.classic => 'Classic',
    _QuoteFontStyle.clean => 'Clean',
    _QuoteFontStyle.bold => 'Bold',
  };
}

class _ShareQuoteCard extends StatelessWidget {
  const _ShareQuoteCard({
    required this.saved,
    required this.background,
    required this.gradientColors,
    required this.quoteStyle,
  });

  final _SavedQuote saved;
  final Color background;
  final List<Color> gradientColors;
  final TextStyle quoteStyle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final foreground = ShelfColors.contrastInk(
      heatInkHigh: c.heatInkHigh,
      heatInkLow: c.heatInkLow,
      on: background,
    );
    final book = saved.book;
    return Semantics(
      label: 'Share image preview',
      image: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: gradientColors.length == 1 ? background : null,
          gradient: gradientColors.length == 1
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradientColors,
                ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.format_quote_rounded, size: 32, color: foreground),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: Text(
                      '“${saved.quote.text}”',
                      style: quoteStyle.copyWith(
                        color: foreground,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(height: 2, width: AppSpacing.xxxl, color: foreground),
            const SizedBox(height: AppSpacing.md),
            if (book != null)
              Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 54,
                    child: BookCoverWidget(
                      book: book.book,
                      width: 40,
                      height: 54,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleLarge.copyWith(
                            color: foreground,
                          ),
                        ),
                        Text(
                          book.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: foreground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            else
              Text(
                'Personal',
                style: AppTextStyles.titleLarge.copyWith(color: foreground),
              ),
            if (saved.quote.page != null && book != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Page ${saved.quote.page}',
                style: AppTextStyles.caption.copyWith(color: foreground),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              'SHELF',
              style: AppTextStyles.sectionHeader.copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
