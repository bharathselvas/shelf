import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../widgets/search_sheet.dart';
import '../widgets/shelf_tab_bar.dart';

/// The user's library, grouped by real reading status.
class ShelfScreen extends StatefulWidget {
  const ShelfScreen({super.key});

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen> {
  int _selectedTab = 0;

  static const List<String> _tabs = [
    'All',
    'Reading',
    'Finished',
    'Want to Read',
  ];

  void _openSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SearchSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);

    final books = switch (_selectedTab) {
      1 => shelf.readingBooks,
      2 => shelf.finishedBooks,
      3 => shelf.wantToReadBooks,
      _ => shelf.allBooks,
    };

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                AppSpacing.xl,
                AppSpacing.screenPadding,
                0,
              ),
              child: Row(
                children: [
                  Text(
                    'YOUR SHELF',
                    style: AppTextStyles.headlineLarge.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Semantics(
                    button: true,
                    label: 'Add a book',
                    child: InkWell(
                      onTap: _openSearch,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                        ),
                        child: const Icon(
                          Icons.add,
                          size: 20,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Bookshelf spine row — hidden when the shelf is empty
            if (shelf.spineBooks.isNotEmpty) ...[
              SizedBox(
                height: 110,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding,
                  ),
                  scrollDirection: Axis.horizontal,
                  itemCount: shelf.spineBooks.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.xs),
                  itemBuilder: (_, i) {
                    final book = shelf.spineBooks[i];
                    return InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BookDetailScreen(book: book),
                        ),
                      ),
                      borderRadius: BorderRadius.circular(AppRadii.xs),
                      child: BookSpineWidget(
                        book: book,
                        width: 38,
                        height: 110,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],

            // Tab bar
            ShelfTabBar(
              tabs: _tabs,
              selectedIndex: _selectedTab,
              onTabSelected: (i) => setState(() => _selectedTab = i),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Book grid
            Expanded(
              child: books.isEmpty
                  ? _EmptyState(
                      tab: _tabs[_selectedTab],
                      shelfIsEmpty: shelf.bookCount == 0,
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenPadding,
                        0,
                        AppSpacing.screenPadding,
                        AppSpacing.xxxl,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 0.55,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: AppSpacing.lg,
                          ),
                      itemCount: books.length,
                      itemBuilder: (_, i) {
                        final book = books[i];
                        return BookGridCard(
                          book: book,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BookDetailScreen(book: book),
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
}

class _EmptyState extends StatelessWidget {
  final String tab;
  final bool shelfIsEmpty;

  const _EmptyState({required this.tab, required this.shelfIsEmpty});

  @override
  Widget build(BuildContext context) {
    // An entirely empty shelf needs different words from an empty filter.
    if (shelfIsEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xxxl,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.auto_stories_outlined,
                size: 56,
                color: AppColors.navInactive,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Your shelf is empty',
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Tap + to search for a book and add it.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.book_outlined,
            size: 56,
            color: AppColors.navInactive,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'No books in "$tab"',
            style: AppTextStyles.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}