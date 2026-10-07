import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../app/state/shelf_state.dart';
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

  /// Debounced search: Firestore-style keystroke storms are what a 400ms
  /// debounce prevents; explicit submission skips the wait.
  void _onChanged(String query) {
    _debounce?.cancel();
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await ShelfScope.read(context).searchBooks(query);
      if (!mounted) return;
      setState(() {
        _searched = true;
        _results = results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searched = true;
        _loading = false;
        // The Google Books provider already wraps failures in a user-safe
        // message; fall back to a generic sentence for unexpected errors.
        _error = e.toString().startsWith('GoogleBooksException')
            ? _messageFor(e)
            : 'Something went wrong searching. Please try again.';
      });
    }
  }

  String _messageFor(Object e) {
    final text = e.toString();
    if (text.contains('timeout')) return 'The search timed out.';
    if (text.contains('network')) {
      return 'No internet connection. You can still browse your saved books.';
    }
    if (text.contains('apiFailure')) {
      return 'Google Books is unavailable right now. Try again shortly.';
    }
    if (text.contains('malformed')) {
      return 'Unexpected response from Google Books.';
    }
    return 'Something went wrong searching. Please try again.';
  }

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
                color: AppColors.border,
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
                  hintStyle: AppTextStyles.bodyMedium,
                  prefixIcon: const Icon(
                    Icons.search,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            // Results
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _SearchError(message: _error!)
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
                            if (!added || !context.mounted) return;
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
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        vertical: AppSpacing.sm,
      ),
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
            color: AppColors.primaryLight,
            child: const Icon(Icons.book, size: 20, color: AppColors.primary),
          ),
        ),
      ),
      title: Text(book.title, style: AppTextStyles.titleMedium),
      subtitle: Text(book.author, style: AppTextStyles.bodySmall),
      onTap: onOpen,
      trailing: isAdded
          ? _Tag(
              label: 'Added',
              background: AppColors.primaryLight,
              foreground: AppColors.primary,
            )
          : InkWell(
              onTap: onAdd,
              child: _Tag(
                label: 'Add to Shelf',
                background: theme.colorScheme.surface,
                foreground: AppColors.primary,
                bordered: true,
              ),
            ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;
  final bool bordered;

  const _Tag({
    required this.label,
    required this.background,
    required this.foreground,
    this.bordered = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
        border: bordered ? Border.all(color: AppColors.border) : null,
      ),
      child: Text(
        label,
        style: AppTextStyles.labelSmall.copyWith(
          color: foreground,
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.search_off,
              size: 48,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              searched
                  ? 'No books match that search'
                  : 'Search Google Books for real book metadata',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
class _SearchError extends StatelessWidget {
  final String message;

  const _SearchError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 48, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.md),
            Text(message, textAlign: TextAlign.center, style: AppTextStyles.bodyMedium),
          ],
        ),
      ),
    );
  }
}
