import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../app/reading_status_label.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../domain/models/book.dart';
import '../../../../domain/models/reading_status.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../domain/models/shelf_book.dart';
import '../../../home/presentation/widgets/page_stepper_widget.dart';
import '../../../session/presentation/widgets/reading_session_panel.dart';
import '../../../session/presentation/widgets/session_history_list.dart';
import '../widgets/book_cover_widget.dart';

/// Detail view for a book.
///
/// The book shown is resolved from the shared shelf state when it is on the
/// shelf, so status and progress are always the real values. The only case
/// where [widget.book] is used directly is an un-added catalogue book, which
/// offers "Add to Shelf".
class BookDetailScreen extends StatefulWidget {
  final ShelfBook book;

  const BookDetailScreen({super.key, required this.book});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final onShelf = shelf.bookById(widget.book.id);
    final book = onShelf ?? widget.book;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // App bar row
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (onShelf != null)
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_horiz,
                        size: 24,
                        color: AppColors.textPrimary,
                      ),
                      onSelected: (value) => _onMenu(value, shelf, book),
                      itemBuilder: (_) => [
                        if (!book.isWantToRead)
                          const PopupMenuItem(
                            value: 'wantToRead',
                            child: Text('Move to Want to Read'),
                          ),
                        const PopupMenuItem(
                          value: 'remove',
                          child: Text('Remove from Shelf'),
                        ),
                      ],
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
            ),

            // Scrollable content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),

                    // Book cover — centered, large. Shared widget keeps the
                    // aspect ratio, radius and fallback identical to Home.
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: BookCoverWidget(
                          book: book.book,
                          borderRadius: AppRadii.md,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Title
                    Text(
                      book.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.headlineLarge.copyWith(
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),

                    // Author
                    Center(
                      child: Text(
                        book.author,
                        style: AppTextStyles.bodyMedium,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),

                    // Genres
                    Center(
                      child: Text(
                        book.genres.join(' · '),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Reading status + page count row
                    _StatusRow(book: book),
                    const SizedBox(height: AppSpacing.lg),

                    // Progress bar — for anything started or finished
                    if (!book.isWantToRead) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        child: LinearProgressIndicator(
                          value: book.progressPercent,
                          minHeight: 3,
                          backgroundColor: theme.dividerColor,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.progressBar,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],

                    // The one primary action for this book's current state.
                    _PrimaryAction(book: book, onShelf: onShelf != null),
                    const SizedBox(height: AppSpacing.xl),

                    // Reading session control — separate from the shelf status
                    // above: this is what turns progress into real history.
                    if (onShelf != null) ...[
                      ReadingSessionPanel(bookId: book.id),
                      const SizedBox(height: AppSpacing.xl),
                    ],

                    // Page control, only while actually reading
                    if (book.isReading) ...[
                      PageStepperWidget(
                        label: 'Current page',
                        currentPage: book.currentPage,
                        onDecrement: () {
                          shelf.updatePage(book.id, book.currentPage - 1);
                        },
                        onIncrement: () {
                          shelf.updatePage(book.id, book.currentPage + 1);
                        },
                      ),
                      const SizedBox(height: AppSpacing.xl),
                    ],

                    // Reading history recorded for this specific book.
                    if (onShelf != null) ...[
                      _BookReadingHistory(bookId: book.id),
                      const SizedBox(height: AppSpacing.xl),
                    ],

                    const Divider(height: 1, color: AppColors.divider),
                    const SizedBox(height: AppSpacing.xl),

                    // Synopsis
                    Text('Synopsis', style: AppTextStyles.headlineSmall),
                    const SizedBox(height: AppSpacing.md),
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
                      const SizedBox(height: AppSpacing.xs),
                      InkWell(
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
                    ] else ...[
                      Text(
                        'No description available.',
                        style: AppTextStyles.bodyLarge.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.7,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),

                    // Extended metadata from the catalogue provider. Each row
                    // renders only when the provider actually supplied it —
                    // nothing is invented.
                    _BookInfoRows(book: book.book),

                    if (book.book.previewLink != null ||
                        book.book.infoLink != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.lg,
                        children: [
                          if (book.book.previewLink != null)
                            _ExternalLink(label: 'Preview', url: book.book.previewLink!),
                          if (book.book.infoLink != null)
                            _ExternalLink(label: 'More info', url: book.book.infoLink!),
                        ],
                      ),
                    ],

                    if (_saleInfo(book.book) != null) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        _saleInfo(book.book)!,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (book.book.buyLink != null)
                        _ExternalLink(label: 'Buy', url: book.book.buyLink!),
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

  void _onMenu(String value, ShelfState shelf, ShelfBook book) async {
    final messenger = ScaffoldMessenger.of(context);
    switch (value) {
      case 'wantToRead':
        await shelf.moveToWantToRead(book.id);
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(content: Text('${book.title} moved to Want to Read')),
        );
      case 'remove':
        await shelf.removeBook(book.id);
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(content: Text('${book.title} removed from shelf')),
        );
        Navigator.pop(context);
    }
  }
}

/// Reading history for one book, read from persisted sessions.
///
/// A small FutureBuilder section rather than a nested route: the screen already
/// scrolls, and this keeps the book's own history next to the controls that
/// produce it.
class _BookReadingHistory extends StatefulWidget {
  final String bookId;

  const _BookReadingHistory({required this.bookId});

  @override
  State<_BookReadingHistory> createState() => _BookReadingHistoryState();
}

class _BookReadingHistoryState extends State<_BookReadingHistory> {
  /// History for this book, read from the repository rather than cached, so it
  /// is always the persisted record.
  Future<List<ReadingSession>> _history = Future.value(const []);

  /// What the last load was for. Both are `null` until the first load, so
  /// [didChangeDependencies] always performs one.
  Object? _loadedFor;
  String? _loadedBookId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Fires on every state notification, so re-read exactly when the open
    // session changed — starting or ending one is the only way a new row can
    // appear here. Assigning the future here is safe: it runs before build.
    final current = ShelfScope.of(context).activeSession;
    if (current == _loadedFor && widget.bookId == _loadedBookId) return;
    _loadedFor = current;
    _loadedBookId = widget.bookId;
    _history = ShelfScope.read(context).bookHistory(widget.bookId);
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    if (!shelf.sessionsSupported) return const SizedBox.shrink();

    return FutureBuilder<List<ReadingSession>>(
      future: _history,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final sessions = snapshot.data ?? const <ReadingSession>[];
        if (sessions.isEmpty) return const SizedBox.shrink();

        final totalPages = sessions.fold(0, (sum, s) => sum + s.pagesRead);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('READING HISTORY', style: AppTextStyles.sectionHeader),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${sessions.length} ${sessions.length == 1 ? 'session' : 'sessions'} · '
              '$totalPages pages recorded',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SessionHistoryList(sessions: sessions),
          ],
        );
      },
    );
  }
}

/// Builds only the metadata rows the provider actually supplied.
class _BookInfoRows extends StatelessWidget {
  final Book book;

  const _BookInfoRows({required this.book});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      if (book.publisher != null) _row('Publisher', book.publisher!),
      if (book.publishedDate != null) _row('Published', book.publishedDate!),
      if (book.language != null) _row('Language', book.language!.toUpperCase()),
      if (book.isbn13 != null) _row('ISBN-13', book.isbn13!),
      if (book.isbn10 != null) _row('ISBN-10', book.isbn10!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      children: [
        Text(
          '$label:  ',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textTertiary,
          ),
        ),
        Expanded(
          child: Text(value, style: AppTextStyles.bodySmall),
        ),
      ],
    ),
  );
}

class _ExternalLink extends StatelessWidget {
  final String label;
  final String url;

  const _ExternalLink({required this.label, required this.url});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: Text(
        label,
        style: AppTextStyles.bodySmall.copyWith(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Human-readable sale line, or null when the provider gave no retail info.
String? _saleInfo(Book book) {
  if (book.saleability == null) return null;
  final parts = <String>[book.saleability!.replaceAll('_', ' ').toLowerCase()];
  if (book.retailPrice != null) {
    parts.add(
      '${book.retailPrice} ${book.retailPriceCurrency ?? ''}'.trim(),
    );
  } else if (book.listPrice != null) {
    parts.add('${book.listPrice} ${book.listPriceCurrency ?? ''}'.trim());
  }
  return parts.join(' · ');
}

/// The single next step available for a book in its current state.
class _PrimaryAction extends StatelessWidget {
  final ShelfBook book;
  final bool onShelf;

  const _PrimaryAction({required this.book, required this.onShelf});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final String label;
    final VoidCallback onPressed;
    late final IconData icon;

    if (!onShelf) {
      label = 'Add to Shelf';
      icon = Icons.add;
      onPressed = () async {
        if (await shelf.addBook(book.book)) {
          messenger.showSnackBar(
            SnackBar(content: Text('${book.title} added to shelf')),
          );
        }
      };
    } else if (book.isWantToRead) {
      label = 'Start Reading';
      icon = Icons.menu_book_outlined;
      onPressed = () {
        shelf.startReading(book.id);
      };
    } else if (book.isReading) {
      label = 'Mark as Finished';
      icon = Icons.check;
      onPressed = () async {
        if (await shelf.finish(book.id)) {
          messenger.showSnackBar(
            SnackBar(content: Text('Finished ${book.title}! 🎉')),
          );
        }
      };
    } else {
      label = 'Read Again';
      icon = Icons.replay;
      onPressed = () {
        shelf.moveToWantToRead(book.id);
      };
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: AppColors.textOnPrimary),
            const SizedBox(width: AppSpacing.sm),
            Text(
              label,
              style: AppTextStyles.headlineSmall.copyWith(
                color: AppColors.textOnPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final ShelfBook book;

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
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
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
        const SizedBox(width: AppSpacing.md),
        Text(
          (book.totalPages == null ? 'Page ${book.currentPage}' : '${book.currentPage} of ${book.totalPages} pages'),
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
