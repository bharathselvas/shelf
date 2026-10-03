import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../mock/mock_books.dart';
import '../../../../mock/models/book.dart';

/// Bottom sheet for searching / adding books.
/// Matches the Figma search-sheet frame.
/// OpenCode: replace book list with real Google Books API search results.
class SearchSheet extends StatefulWidget {
  const SearchSheet({super.key});

  @override
  State<SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<SearchSheet> {
  final _controller = TextEditingController();
  List<Book> _results = MockBooks.allBooks;

  void _onSearch(String query) {
    if (query.isEmpty) {
      setState(() => _results = MockBooks.allBooks);
      return;
    }
    final q = query.toLowerCase();
    setState(() {
      _results = MockBooks.allBooks
          .where((b) =>
              b.title.toLowerCase().contains(q) ||
              b.author.toLowerCase().contains(q))
          .toList();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Search field
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: TextField(
                controller: _controller,
                onChanged: _onSearch,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search books...',
                  hintStyle: AppTextStyles.bodyMedium,
                  prefixIcon:
                      const Icon(Icons.search, color: AppColors.textSecondary),
                  filled: true,
                  fillColor: AppColors.surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            // Results
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _results.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final book = _results[i];
                  final isAdded = book.status != ReadingStatus.wantToRead ||
                      MockBooks.allBooks.any((b) => b.id == book.id);
                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 8),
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
                          child: const Icon(Icons.book,
                              size: 20, color: AppColors.primary),
                        ),
                      ),
                    ),
                    title: Text(book.title, style: AppTextStyles.titleMedium),
                    subtitle: Text(book.author,
                        style: AppTextStyles.bodySmall),
                    trailing: isAdded
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('Added',
                                style: AppTextStyles.labelSmall.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                )),
                          )
                        : const Icon(Icons.add,
                            color: AppColors.textSecondary),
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
