import 'package:flutter/material.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/core/constants/app_spacing.dart';
import 'package:shelf/core/theme/app_text_styles.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/core/theme/shelf_colors.dart';

/// Reusable book cover widget with proper aspect ratio.
/// Displays network image or fallback gradient cover.
class BookCoverWidget extends StatelessWidget {
  final Book book;
  final double? width;
  final double? height;
  final double borderRadius;

  const BookCoverWidget({
    super.key,
    required this.book,
    this.width,
    this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: AspectRatio(
        aspectRatio: width != null && height != null ? width! / height! : 2 / 3,
        child: _buildCover(),
      ),
    );
  }

  Widget _buildCover() {
    return Image.network(
      book.coverUrl,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _FallbackCover(book: book),
      loadingBuilder: (_, child, progress) {
        if (progress == null) return child;
        return _FallbackCover(book: book);
      },
    );
  }
}

/// Fallback cover rendered when network image is unavailable.
class _FallbackCover extends StatelessWidget {
  final Book book;

  const _FallbackCover({required this.book});

  List<Color> _colors(BuildContext context) {
    // Deterministic across runs (String.hashCode is not stable), so the
    // fallback colour never flickers between restarts.
    var hash = 0;
    for (final unit in book.id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final palette = context.c.coverPalette;
    return palette[hash % palette.length];
  }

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
      // A cover is a fixed aspect ratio, so at a large text scale the title
      // and author needed more height than the artwork had. Each text now
      // takes the room that is left and ellipsizes, instead of overflowing
      // the cover.
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 16),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                book.title,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmall.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  height: 1.3,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                book.author,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: inkMuted,
                  fontSize: 9,
                ),
              ),
            ),
          ),
        ],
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
        icon: Icons.play_arrow_rounded,
      ),
    if (book.isReading)
      const (
        action: 'finish',
        label: 'Mark Finished',
        icon: Icons.check_rounded,
      ),
    if (!book.isWantToRead)
      const (
        action: 'wantToRead',
        label: 'Move to Want to Read',
        icon: Icons.bookmark_border_rounded,
      ),
    const (
      action: 'details',
      label: 'View Details',
      icon: Icons.info_outline_rounded,
    ),
    const (
      action: 'remove',
      label: 'Remove from Shelf',
      icon: Icons.delete_outline_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                BookCoverWidget(book: book.book, borderRadius: 8),
                // Status badge over the cover: visible at grid scale without
                // spending a row on it.
                Positioned(top: 4, left: 4, child: _StatusDot(book: book)),
                if (onAction != null)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: _ActionMenu(
                      book: book,
                      onAction: (action) => onAction!(action, book),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelMedium.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(
              color: c.inkSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 4),
          // Progress line. Books with no known page count show the page they
          // reached instead of a misleading 0%.
          if (!book.isWantToRead || book.currentPage > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(
                value: book.totalPages == null ? null : book.progressPercent,
                minHeight: 3,
                backgroundColor: c.track,
                valueColor: AlwaysStoppedAnimation<Color>(
                  book.isFinished ? c.success : c.primary,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              book.totalPages == null
                  ? 'Page ${book.currentPage}'
                  : '${book.progressPercentInt}%',
              style: AppTextStyles.caption.copyWith(
                color: c.inkTertiary,
                fontSize: 10,
              ),
            ),
          ],
        ],
      ),
    );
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
      ReadingStatus.reading => (
        c.readingTag,
        Icons.menu_book_rounded,
        'Reading',
      ),
      ReadingStatus.finished => (
        c.finishedTag,
        Icons.check_rounded,
        'Finished',
      ),
      ReadingStatus.wantToRead => (
        c.wantTag,
        Icons.bookmark_rounded,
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

/// The per-book quick-action menu.
///
/// The menu is built from [BookGridCard.actionsFor], so an action is only ever
/// offered when it is legal for the book's current status.
class _ActionMenu extends StatelessWidget {
  final ShelfBook book;
  final ValueChanged<String> onAction;

  const _ActionMenu({required this.book, required this.onAction});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Actions for ${book.title}',
      padding: EdgeInsets.zero,
      iconSize: 18,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Icon(
        Icons.more_vert,
        color: context.c.ink,
        // The button sits over an arbitrary cover image, so it carries its own
        // scrim rather than relying on the cover being dark.
        shadows: const [Shadow(blurRadius: 3, color: Color(0x99000000))],
      ),
      onSelected: onAction,
      itemBuilder: (_) => [
        for (final action in BookGridCard.actionsFor(book))
          PopupMenuItem(
            value: action.action,
            child: Row(
              children: [
                Icon(action.icon, size: 18, color: context.c.inkSecondary),
                const SizedBox(width: 12),
                Text(
                  action.label,
                  style: AppTextStyles.bodyLarge.copyWith(color: context.c.ink),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Thin vertical spine shown in the shelf header row.
class BookSpineWidget extends StatelessWidget {
  final ShelfBook book;
  final double width;
  final double height;

  const BookSpineWidget({
    super.key,
    required this.book,
    this.width = 36,
    this.height = 100,
  });

  Color _color(BuildContext context) {
    var hash = 0;
    for (final unit in book.id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final palette = context.c.coverPalette;
    return palette[hash % palette.length].first;
  }

  /// The title ink is chosen per fill, matching the [ShelfColors] pattern for
  /// ink-on-fill decisions: deterministic swatches must not force one fixed ink
  /// that is invisible on some of them. The lighter hues (gold `#E9C46A`) need
  /// dark text, the darker ones need light — decided by the fill's own
  /// luminance rather than by a separate hardcoded list.
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final color = _color(context);
    final titleInk = ShelfColors.contrastInk(
      heatInkHigh: c.heatInkHigh,
      heatInkLow: c.heatInkLow,
      on: color,
    );
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadii.xs),
      ),
      child: RotatedBox(
        quarterTurns: 3,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              book.title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: titleInk,
                fontSize: 7,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
