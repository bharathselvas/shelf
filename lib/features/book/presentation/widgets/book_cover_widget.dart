import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:shelf/core/widgets/shelf_dialogs.dart';
import 'package:shelf/core/platform/haptics.dart';
import 'package:shelf/core/constants/app_spacing.dart';
import 'package:shelf/core/images/disk_cached_image.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/core/theme/app_text_styles.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/core/theme/shelf_colors.dart';
import 'package:shelf/app/state/shelf_state.dart';

import '../../../../core/theme/app_icons.dart';

/// Reusable book cover widget with proper aspect ratio.
/// Displays network image or fallback gradient cover.
class BookCoverWidget extends StatefulWidget {
  final Book book;
  final double? width;
  final double? height;
  final double borderRadius;

  const BookCoverWidget({
    super.key,
    required this.book,
    this.width,
    this.height,
    this.borderRadius = AppRadii.cover,
  });

  @override
  State<BookCoverWidget> createState() => _BookCoverWidgetState();
}

class _BookCoverWidgetState extends State<BookCoverWidget> {
  bool _refreshStarted = false;

  @override
  void didUpdateWidget(covariant BookCoverWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.id != widget.book.id) _refreshStarted = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_refreshStarted) return;
    _refreshStarted = true;
    final state = context.getInheritedWidgetOfExactType<ShelfScope>()?.notifier;
    if (state == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final refreshed = await state.refreshStaleBookCover(widget.book.id);
      if (refreshed && mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ShelfScope>();
    final book = scope?.notifier?.bookById(widget.book.id)?.book ?? widget.book;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AspectRatio(aspectRatio: _aspectRatio, child: _buildCover(book)),
    );
  }

  double get _aspectRatio {
    final width = widget.width;
    final height = widget.height;
    if (width == null ||
        height == null ||
        !width.isFinite ||
        !height.isFinite ||
        width <= 0 ||
        height <= 0) {
      return 2 / 3;
    }
    final ratio = width / height;
    return ratio.isFinite ? ratio : 2 / 3;
  }

  Widget _buildCover(Book book) {
    if (book.coverUrl.isEmpty) return _FallbackCover(book: book);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Decode at the size the cover is drawn, not the source size: a
        // shelf of full-resolution covers is tens of megabytes of bitmaps.
        final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
        final width = constraints.hasBoundedWidth
            ? (constraints.maxWidth * dpr).round()
            : null;
        return Image(
          image: ResizeImage.resizeIfNeeded(
            width == null || width <= 0 ? null : width,
            null,
            DiskCachedImage(book.coverUrl),
          ),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _FallbackCover(book: book),
          frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) return child;
            return _FallbackCover(book: book);
          },
        );
      },
    );
  }
}

/// Fallback cover rendered when network image is unavailable.
class _FallbackCover extends StatelessWidget {
  final Book book;

  const _FallbackCover({required this.book});

  List<Color> _colors(BuildContext context) =>
      context.c.coverColorsFor(book.id);

  @override
  Widget build(BuildContext context) {
    // The gradients above are deliberately dark and saturated in *both*
    // themes, so the ink on them does not flip with the theme — it comes from
    // a dedicated token that records that, rather than from a bare
    // `Colors.white` that would look like an oversight on the next audit.
    final ink = context.c.coverFallbackInk;
    final inkMuted = context.c.coverFallbackInkMuted;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _colors(context),
        ),
      ),
      // Printed cover art: the type is sized from the cover's own width (a
      // thumbnail and the Book Detail cover are the same design at different
      // scales) and never from the reader's text size. Below thumbnail size a
      // title cannot be set legibly, so just its initial is shown — clipped
      // fragments like "T / Ka" read as a rendering fault.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 120.0;
          if (width < 64) {
            final initial = book.title.trim().isEmpty
                ? '?'
                : book.title.trim().characters.first.toUpperCase();
            return Center(
              child: Text(
                initial,
                textScaler: TextScaler.noScaling,
                style: AppTextStyles.bodySmall.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w700,
                  fontSize: width * 0.45,
                  height: 1,
                ),
              ),
            );
          }
          final titleSize = (width * 0.085).clamp(10.0, 18.0);
          final inset = (width * 0.07).clamp(8.0, 16.0);
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(height: inset * 2),
              Flexible(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Text(
                    book.title,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    textScaler: TextScaler.noScaling,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: titleSize,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
              SizedBox(height: inset),
              Flexible(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Text(
                    book.author,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    textScaler: TextScaler.noScaling,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: inkMuted,
                      fontSize: titleSize - 1,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Grid card used in the Shelf/Library screen.
///
/// Shows what the Figma grid showed (cover, title, author) plus the status and
/// progress that make a library scannable without opening a book. The action
/// menu carries the real shelf operations; each one is only offered when it
/// is legal for the book's current status, so no menu item can ever fail.
class BookGridCard extends StatelessWidget {
  final ShelfBook book;
  final VoidCallback onTap;

  /// Runs one of the quick actions: `startReading`, `finish`, `wantToRead`,
  /// `remove`, or `details`.
  final void Function(String action, ShelfBook book)? onAction;

  const BookGridCard({
    super.key,
    required this.book,
    required this.onTap,
    this.onAction,
  });

  /// The actions legal for a book in its current status, in menu order.
  static List<({String action, String label, IconData icon})> actionsFor(
    ShelfBook book,
  ) => [
    if (book.isWantToRead)
      const (
        action: 'startReading',
        label: 'Start Reading',
        icon: AppIcons.playFill,
      ),
    if (!book.isFinished)
      const (
        action: 'finish',
        label: 'Mark Finished',
        icon: AppIcons.checkmark,
      ),
    if (!book.isWantToRead)
      const (
        action: 'wantToRead',
        label: 'Move to Want to Read',
        icon: AppIcons.bookmark,
      ),
    const (action: 'details', label: 'View Details', icon: AppIcons.infoCircle),
    const (action: 'remove', label: 'Remove from Shelf', icon: AppIcons.trash),
  ];

  static final TextStyle _titleStyle = AppTextStyles.labelMedium.copyWith(
    fontWeight: FontWeight.w600,
    fontSize: 13,
  );
  static final TextStyle _authorStyle = AppTextStyles.caption.copyWith(
    fontSize: 11,
  );
  static final TextStyle _progressStyle = AppTextStyles.caption.copyWith(
    fontSize: 10,
  );

  /// Covers are drawn at a book's 2:3 proportions.
  static const double coverAspect = 2 / 3;

  static const double _gapBelowCover = 6;
  static const double _progressBlock = 4 + 3 + 3;

  /// The height of everything below the cover, at the reader's text size.
  ///
  /// Measured with the same styles the card renders, so the grid can give
  /// every card exactly the room it needs: a fixed aspect ratio squashed the
  /// covers as text grew.
  static double textBlockHeight(BuildContext context) {
    // Merged with the ambient style exactly as Text does, so the line height
    // matches what is rendered.
    final ambient = DefaultTextStyle.of(context).style;
    double line(TextStyle style) => (TextPainter(
      text: TextSpan(text: 'Ag', style: ambient.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      textHeightBehavior: DefaultTextStyle.of(context).textHeightBehavior,
      maxLines: 1,
    )..layout()).height;
    return _gapBelowCover +
        line(_titleStyle) +
        line(_authorStyle) +
        _progressBlock +
        line(_progressStyle) +
        2;
  }

  /// The full card height for a column of [width].
  static double heightFor(BuildContext context, double width) =>
      width / coverAspect + textBlockHeight(context);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final knownTotal = (book.totalPages ?? 0) > 0;
    final actions = onAction == null ? null : actionsFor(book);
    final card = InkWell(
      onTap: onTap,
      onLongPress: actions == null ? null : () => _showActions(context),
      borderRadius: BorderRadius.circular(AppRadii.cover),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Every cover in a row is the same height, whatever the text below.
          AspectRatio(
            aspectRatio: coverAspect,
            child: Stack(
              fit: StackFit.expand,
              children: [
                BookCoverHero(
                  bookId: book.id,
                  child: BookCoverWidget(
                    book: book.book,
                    borderRadius: AppRadii.cover,
                  ),
                ),
                // Status badge over the cover: visible at grid scale without
                // spending a row on it.
                Positioned(top: 4, left: 4, child: _StatusDot(book: book)),
              ],
            ),
          ),
          const SizedBox(height: _gapBelowCover),
          Text(
            book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _titleStyle.copyWith(color: c.ink),
          ),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _authorStyle.copyWith(color: c.inkSecondary),
          ),
          // Progress line. Books with no known page count show the page they
          // reached instead of a misleading 0% — and no bar: a null value
          // drew an indeterminate bar that animated forever, reading as
          // "loading".
          if (!book.isWantToRead || book.currentPage > 0) ...[
            const SizedBox(height: 4),
            if (knownTotal)
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: LinearProgressIndicator(
                  value: book.progressPercent,
                  minHeight: 3,
                  backgroundColor: c.track,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    book.isFinished ? c.success : c.primary,
                  ),
                ),
              )
            else
              const SizedBox(height: 3),
            const SizedBox(height: 3),
            Text(
              knownTotal
                  ? '${book.progressPercentInt}%'
                  : 'Page ${book.currentPage}',
              maxLines: 1,
              style: _progressStyle.copyWith(color: c.inkTertiary),
            ),
          ],
        ],
      ),
    );
    if (actions == null) return card;
    // Long-press is the iOS gesture for a book's actions; VoiceOver and
    // TalkBack users get the same list as custom actions on the card.
    return Semantics(
      customSemanticsActions: {
        for (final action in actions)
          CustomSemanticsAction(label: action.label): () =>
              onAction!(action.action, book),
      },
      child: card,
    );
  }

  Future<void> _showActions(BuildContext context) async {
    Haptics.medium();
    final picked = await showShelfActions<String>(
      context,
      title: book.title,
      actions: [
        for (final action in actionsFor(book))
          ShelfAction(
            action.action,
            action.label,
            destructive: action.action == 'remove',
          ),
      ],
    );
    if (picked != null) onAction?.call(picked, book);
  }
}

/// The status indicator on a grid card: a dot, plus a semantic label.
///
/// A dot alone would be colour-only information, so the shape differs per
/// status and the semantics name it.
class _StatusDot extends StatelessWidget {
  final ShelfBook book;

  const _StatusDot({required this.book});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (color, icon, label) = switch (book.status) {
      ReadingStatus.reading => (c.readingTag, AppIcons.bookFill, 'Reading'),
      ReadingStatus.finished => (c.finishedTag, AppIcons.checkmark, 'Finished'),
      ReadingStatus.wantToRead => (
        c.wantTag,
        AppIcons.bookmarkFill,
        'Want to read',
      ),
    };

    return Semantics(
      label: '$label, ${book.progressLabel}',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: c.card.withValues(alpha: 0.9),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 11, color: color),
      ),
    );
  }
}

/// Flies a book's cover from the shelf grid into Book Detail, as iOS Books
/// does. Each grid shows a book once, so the tag is unique within a route.
class BookCoverHero extends StatelessWidget {
  const BookCoverHero({super.key, required this.bookId, required this.child});

  final String bookId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Reduce Motion: the cover simply appears in place.
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return Hero(
      tag: 'shelf-cover-$bookId',
      // Transparent Material keeps the fallback cover's text styled while it
      // is in flight above both pages.
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
