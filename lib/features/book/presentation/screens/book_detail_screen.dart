import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../mock/models/book.dart';

class BookDetailScreen extends StatefulWidget {
  final Book book;

  const BookDetailScreen({super.key, required this.book});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final progress = book.progressPercent;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // App bar row
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 20, color: AppColors.textPrimary),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.more_horiz,
                        size: 24, color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),

            // Scrollable content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),

                    // Book cover — centered, large
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        child: SizedBox(
                          width: 200,
                          height: 280,
                          child: Image.network(
                            book.coverUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                _FallbackCover(book: book),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Title
                    Text(
                      book.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headlineLarge.copyWith(
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Author
                    Center(
                      child: Text(
                        book.author,
                        style: AppTextStyles.bodyMedium,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Genres
                    Center(
                      child: Text(
                        book.genres.join(' · '),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Reading status + page count row
                    _StatusRow(book: book),
                    const SizedBox(height: 16),

                    // Progress bar (only if reading)
                    if (book.status == ReadingStatus.reading) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          minHeight: 3,
                          backgroundColor: AppColors.progressTrack,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.progressBar),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    const Divider(height: 1, color: AppColors.divider),
                    const SizedBox(height: 20),

                    // Synopsis
                    Text('Synopsis',
                        style: AppTextStyles.headlineSmall),
                    const SizedBox(height: 12),
                    if (book.synopsis != null) ...[
                      AnimatedCrossFade(
                        firstChild: Text(
                          book.synopsis!,
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyLarge.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.7,
                          ),
                        ),
                        secondChild: Text(
                          book.synopsis!,
                          style: AppTextStyles.bodyLarge.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.7,
                          ),
                        ),
                        crossFadeState: _isExpanded
                            ? CrossFadeState.showSecond
                            : CrossFadeState.showFirst,
                        duration: const Duration(milliseconds: 200),
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () =>
                            setState(() => _isExpanded = !_isExpanded),
                        child: Text(
                          _isExpanded ? 'show less' : 'read more',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final Book book;

  const _StatusRow({required this.book});

  Color get _statusColor {
    switch (book.status) {
      case ReadingStatus.reading:
        return AppColors.tagReading;
      case ReadingStatus.finished:
        return AppColors.tagFinished;
      case ReadingStatus.wantToRead:
        return AppColors.tagWantToRead;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _statusColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Text(
            book.status.label,
            style: AppTextStyles.labelSmall.copyWith(
              color: _statusColor,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '${book.currentPage} of ${book.totalPages} pages',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _FallbackCover extends StatelessWidget {
  final Book book;
  const _FallbackCover({required this.book});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFD4B896),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            book.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
