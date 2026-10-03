import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../mock/mock_books.dart';
import '../../../../mock/models/book.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../widgets/shelf_tab_bar.dart';
import '../widgets/search_sheet.dart';

class ShelfScreen extends StatefulWidget {
  const ShelfScreen({super.key});

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedTab = 0;

  final List<String> _tabs = ['All', 'Reading', 'Finished', 'Want to Read'];

  List<Book> get _displayedBooks {
    switch (_selectedTab) {
      case 0:
        return MockBooks.allBooks;
      case 1:
        return MockBooks.readingBooks;
      case 2:
        return MockBooks.finishedBooks;
      case 3:
        return MockBooks.wantToReadBooks;
      default:
        return MockBooks.allBooks;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() => _selectedTab = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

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
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenPadding, 20, AppSpacing.screenPadding, 0),
              child: Row(
                children: [
                  Text('YOUR SHELF',
                      style: AppTextStyles.headlineLarge.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      )),
                  const Spacer(),
                  GestureDetector(
                    onTap: _openSearch,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.add,
                          size: 20, color: AppColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Bookshelf spine row
            SizedBox(
              height: 110,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding),
                scrollDirection: Axis.horizontal,
                itemCount: MockBooks.shelfSpineBooks.length,
                separatorBuilder: (_, _) => const SizedBox(width: 4),
                itemBuilder: (_, i) => BookSpineWidget(
                  book: MockBooks.shelfSpineBooks[i],
                  width: 38,
                  height: 110,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Tab bar
            ShelfTabBar(
              tabs: _tabs,
              selectedIndex: _selectedTab,
              onTabSelected: (i) {
                setState(() => _selectedTab = i);
                _tabController.animateTo(i);
              },
            ),
            const SizedBox(height: AppSpacing.lg),

            // Book grid
            Expanded(
              child: _displayedBooks.isEmpty
                  ? _EmptyState(tab: _tabs[_selectedTab])
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenPadding,
                          0,
                          AppSpacing.screenPadding,
                          AppSpacing.xxxl),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        childAspectRatio: 0.55,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 16,
                      ),
                      itemCount: _displayedBooks.length,
                      itemBuilder: (_, i) {
                        final book = _displayedBooks[i];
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
  const _EmptyState({required this.tab});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.book_outlined, size: 56, color: AppColors.navInactive),
          const SizedBox(height: 16),
          Text('No books in "$tab"',
              style: AppTextStyles.bodyMedium),
        ],
      ),
    );
  }
}
