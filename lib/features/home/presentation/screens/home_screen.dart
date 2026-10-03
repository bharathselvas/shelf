import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../mock/mock_books.dart';
import '../../../../mock/models/book.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../widgets/page_stepper_widget.dart';
import '../widgets/reading_progress_bar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentPage = MockBooks.currentlyReading.currentPage;

  void _changePage(int delta) {
    setState(() {
      final book = MockBooks.currentlyReading;
      _currentPage = (_currentPage + delta).clamp(0, book.totalPages);
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = MockBooks.currentlyReading;
    final progress = _currentPage / book.totalPages;

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: AppSpacing.xl),
              // Book cover
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding),
                child: GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BookDetailScreen(book: book),
                    ),
                  ),
                  child: AspectRatio(
                    aspectRatio: 0.65,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      child: Image.network(
                        book.coverUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            _BookCoverFallback(book: book),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Title and author
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding),
                child: Column(
                  children: [
                    Text(
                      book.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headlineLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      book.author,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Progress bar with label
                    ReadingProgressBar(
                      progress: progress,
                      label: '$_currentPage of ${book.totalPages} pages'
                          ' (${(progress * 100).toStringAsFixed(0)}%)',
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Page stepper row
                    PageStepperWidget(
                      label: 'Ended on page',
                      currentPage: _currentPage,
                      onDecrement: () => _changePage(-1),
                      onIncrement: () => _changePage(1),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Log Progress button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          // TODO: OpenCode — connect to Supabase reading progress save
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Progress logged! ✓'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding:
                              const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadii.lg),
                          ),
                        ),
                        child: Text(
                          'Log Progress',
                          style: AppTextStyles.headlineSmall.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookCoverFallback extends StatelessWidget {
  final Book book;
  const _BookCoverFallback({required this.book});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD4B896), Color(0xFF8B7355)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            book.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ),
      ),
    );
  }
}
