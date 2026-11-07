import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../book/presentation/screens/book_detail_screen.dart';
import '../../../book/presentation/widgets/book_cover_widget.dart';
import '../../../shared/presentation/widgets/shelf_content_frame.dart';
import '../../../session/presentation/widgets/reading_session_panel.dart';
import '../widgets/page_stepper_widget.dart';
import '../widgets/reading_progress_bar.dart';
import '../widgets/today_summary.dart';

/// Home shows the book currently being read, straight from the shared state.
///
/// When nothing is being read it says so, rather than inventing a book.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final book = shelf.currentlyReading;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: ShelfContentFrame(
          maxWidth: 760,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.lg,
                    AppSpacing.screenPadding,
                    0,
                  ),
                  child: TodaySummary(),
                ),
                const SizedBox(height: AppSpacing.lg),
                book == null ? const _NoCurrentBook() : _Reading(book: book),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Reading extends StatefulWidget {
  final ShelfBook book;

  const _Reading({required this.book});

  @override
  State<_Reading> createState() => _ReadingState();
}

class _ReadingState extends State<_Reading> {
  /// Page the user has stepped to but not yet logged. `null` means the shown
  /// page is the saved page. This is what makes "Log Progress" a real commit
  /// instead of a decorative button.
  int? _draft;

  @override
  void didUpdateWidget(covariant _Reading oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Saved progress changed elsewhere — a stale draft would be misleading.
    if (oldWidget.book.currentPage != widget.book.currentPage) {
      _draft = null;
    }
  }

  int get _page => _draft ?? widget.book.currentPage;

  bool get _hasUnloggedChange =>
      _draft != null && _draft != widget.book.currentPage;

  void _step(int delta) {
    final bookTotal = widget.book.totalPages;
    final max = bookTotal != null && bookTotal > 0 ? bookTotal : null;
    final next = _page + delta;
    setState(
      () => _draft = next < 0 ? 0 : (max != null && next > max ? max : next),
    );
  }

  void _logProgress() async {
    final shelf = ShelfScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!_hasUnloggedChange) {
      messenger.showSnackBar(const SnackBar(content: Text('No change to log')));
      return;
    }
    final page = _page;
    final total = widget.book.totalPages;
    await shelf.updatePage(widget.book.id, page);
    if (!mounted) return;
    setState(() => _draft = null);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          total == null ? 'Logged page $page' : 'Logged page $page of $total',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final book = widget.book;
    final saved = book.currentPage;
    final preview = _page;

    return Column(
      children: [
        const SizedBox(height: AppSpacing.xl),

        // A compact cover beside the current reading context makes the book
        // prominent without pushing its controls below a full-screen image.
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 116,
                child: InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BookDetailScreen(book: book),
                    ),
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  child: BookCoverWidget(
                    book: book.book,
                    borderRadius: AppRadii.md,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CURRENTLY READING',
                      style: AppTextStyles.sectionHeader.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      book.title,
                      style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      book.author,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    ReadingProgressBar(
                      progress: book.progressPercent,
                      label: book.progressLabel,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
          ),
          child: Column(
            children: [
              // Page stepper — stages a page, committed by "Log Progress"
              PageStepperWidget(
                label: 'Ended on page',
                currentPage: preview,
                onDecrement: () => _step(-1),
                onIncrement: () => _step(1),
              ),
              const SizedBox(height: AppSpacing.xl),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _logProgress,
                  child: Text(
                    'Log Progress',
                    style: AppTextStyles.headlineSmall.copyWith(
                      color: c.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              // Marks the unlogged page as saved progress.
              if (_hasUnloggedChange) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Unsaved — page $preview, still saved at $saved',
                  style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                ),
              ],
              const SizedBox(height: AppSpacing.md),

              // Reading session control — turns the page steps above into real,
              // recorded history.
              ReadingSessionPanel(bookId: book.id),
              const SizedBox(height: AppSpacing.lg),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BookDetailScreen(book: book),
                    ),
                  ),
                  child: Text(
                    'Book Details',
                    style: AppTextStyles.headlineSmall.copyWith(
                      color: c.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xxxl),
            ],
          ),
        ),
      ],
    );
  }
}

class _NoCurrentBook extends StatelessWidget {
  const _NoCurrentBook();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenPadding,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: 56,
              // Semantic, not the light-only literal: the dark theme has its own
              // navInactive so this placeholder stays legible on a dark surface.
              color: context.c.navInactive,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              "You're not reading anything yet",
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Add a book from the Shelf tab to start tracking progress.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
