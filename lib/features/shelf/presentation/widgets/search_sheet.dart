import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../data/google_books/google_books_book_repository.dart';
import '../../../../domain/models/book.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';

/// Bottom sheet for searching Google Books and adding books to the shelf.
///
/// "Add to Shelf" vs "Added" is derived from the shared [ShelfState], so it
/// always reflects what is actually on the shelf.
class SearchSheet extends StatefulWidget {
  const SearchSheet({super.key});

  @override
  State<SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<SearchSheet> {
  final _controller = TextEditingController();
  Timer? _debounce;

  List<Book> _results = const [];
  bool _searched = false;
  bool _loading = false;
  String? _error;
  bool _canRetry = true;

  /// The most recently submitted query, so Retry repeats it verbatim.
  String _lastQuery = '';
  int _requestId = 0;

  /// Debounced search: Firestore-style keystroke storms are what a 400ms
  /// debounce prevents; explicit submission skips the wait.
  void _onChanged(String query) {
    _debounce?.cancel();
    _requestId++;
    if (query.trim().isEmpty) {
      setState(() {
        _results = const [];
        _searched = false;
        _error = null;
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _run(query));
  }

  void _run(String query) async {
    _debounce?.cancel();
    final requestId = ++_requestId;
    // A second keystroke-driven search supersedes an in-flight one; remember
    // the query so the error state's Retry re-runs what actually failed.
    _lastQuery = query;
    setState(() {
      _loading = true;
      _error = null;
      _canRetry = true;
    });
    try {
      final results = await ShelfScope.read(context).searchBooks(query);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searched = true;
        _results = results;
        _loading = false;
      });
    } on GoogleBooksException catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searched = true;
        _loading = false;
        _error = _messageFor(e);
        _canRetry = e.kind != GoogleBooksErrorKind.apiKeyRequired;
      });
    } on Object {
      // Anything else is a bug rather than a provider failure; say so plainly
      // instead of pretending it was a network problem.
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _searched = true;
        _loading = false;
        _error = 'Something went wrong searching. Please try again.';
      });
    }
  }

  /// Maps a typed provider failure to a sentence a reader can act on.
  ///
  /// Switches on the enum rather than matching `toString()`, which is a
  /// formatting detail and changes whenever a message is reworded.
  String _messageFor(GoogleBooksException e) => switch (e.kind) {
    GoogleBooksErrorKind.timeout => 'The search timed out. Try again.',
    GoogleBooksErrorKind.network =>
      'No internet connection. You can still browse your saved books.',
    GoogleBooksErrorKind.apiFailure =>
      e.statusCode == 429
          ? 'Google Books is rate limiting searches. Try again shortly.'
          : 'Google Books is unavailable right now. Try again shortly.',
    GoogleBooksErrorKind.apiKeyRequired =>
      'Google Books API key is missing or invalid, or the Books API is not '
          'enabled. Configure GOOGLE_BOOKS_API_KEY and restart Shelf.',
    GoogleBooksErrorKind.quotaExceeded =>
      'Google Books search quota is exhausted. Check the API key quota and '
          'try again later.',
    GoogleBooksErrorKind.malformed => 'Unexpected response from Google Books.',
    GoogleBooksErrorKind.invalidQuery => 'That search looks incomplete.',
    GoogleBooksErrorKind.notFound => 'No such book.',
  };

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final theme = Theme.of(context);
    final c = context.c;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Material(
        // A Material (not a decorated Container) is required here: the result
        // rows are ListTiles, which paint their background on the nearest
        // Material ancestor and assert if one is missing.
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.xl),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(
                top: AppSpacing.md,
                bottom: AppSpacing.sm,
              ),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Search field
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
                vertical: AppSpacing.sm,
              ),
              child: TextField(
                controller: _controller,
                onChanged: _onChanged,
                onSubmitted: _run,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search books...',
                  prefixIcon: Icon(Icons.search, color: c.inkSecondary),
                ),
              ),
            ),
            // Results
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _SearchError(
                      message: _error!,
                      onRetry: _canRetry ? () => _run(_lastQuery) : null,
                    )
                  : _results.isEmpty
                  ? _NoResults(searched: _searched)
                  : ListView.separated(
                      controller: scrollController,
                      padding: EdgeInsets.only(
                        left: AppSpacing.screenPadding,
                        right: AppSpacing.screenPadding,
                        // Keep the last row clear of the software keyboard.
                        bottom:
                            MediaQuery.viewInsetsOf(context).bottom +
                            AppSpacing.screenPadding,
                      ),
                      itemCount: _results.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final book = _results[i];
                        final isAdded = shelf.contains(book.id);
                        return _ResultTile(
                          book: book,
                          isAdded: isAdded,
                          onOpen: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BookDetailScreen(
                                  book: ShelfBook(book: book),
                                ),
                              ),
                            );
                          },
                          onAdd: () async {
                            final added = await shelf.addBook(book);
                            if (!context.mounted) return;
                            if (!added) {
                              // A refused add — most often because the book is
                              // already shelved. Say so: a button that silently
                              // does nothing is indistinguishable from a bug,
                              // and the reader is left wondering whether it
                              // worked.
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    shelf.lastFailureMessage ??
                                        'That book could not be added.',
                                  ),
                                ),
                              );
                              return;
                            }
                            setState(() {});
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('${book.title} added to shelf'),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  final Book book;
  final bool isAdded;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  const _ResultTile({
    required this.book,
    required this.isAdded,
    required this.onOpen,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          book.coverUrl,
          width: 40,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            width: 40,
            height: 56,
            color: c.primaryContainer,
            child: Icon(Icons.book, size: 20, color: c.onPrimaryContainer),
          ),
        ),
      ),
      title: Text(
        book.title,
        style: AppTextStyles.titleMedium.copyWith(color: c.ink),
      ),
      subtitle: Text(
        book.author,
        style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
      ),
      onTap: onOpen,
      trailing: isAdded
          ? const _Tag(label: 'On shelf')
          : Semantics(
              button: true,
              label: 'Add ${book.title} to your shelf',
              child: InkWell(
                onTap: onAdd,
                child: _Tag(label: 'Add to Shelf', bordered: true),
              ),
            ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final bool bordered;

  const _Tag({required this.label, this.bordered = false});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bordered ? Colors.transparent : c.primaryContainer,
        borderRadius: BorderRadius.circular(6),
        border: bordered ? Border.all(color: c.border) : null,
      ),
      child: Text(
        label,
        style: AppTextStyles.labelSmall.copyWith(
          color: c.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  final bool searched;

  const _NoResults({required this.searched});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 48, color: c.inkTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(
              searched
                  ? 'No books match that search'
                  : 'Search Google Books for real book metadata',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A failed search. The message comes from the provider layer and is already
/// user-safe; [onRetry] re-runs the same query so the reader is never stranded
/// on a dead end.
class _SearchError extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const _SearchError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_outlined, size: 48, color: c.inkTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}
