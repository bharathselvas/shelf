import 'package:flutter/material.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/core/theme/app_text_styles.dart';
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
        aspectRatio: width != null && height != null
            ? width! / height!
            : 2 / 3,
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

  static const List<List<Color>> _palettes = [
    [Color(0xFF6C63FF), Color(0xFF4A45B5)],
    [Color(0xFF2D6A4F), Color(0xFF1B4332)],
    [Color(0xFFE76F51), Color(0xFF9B4520)],
    [Color(0xFF457B9D), Color(0xFF1D3557)],
    [Color(0xFF8B5CF6), Color(0xFF5B21B6)],
    [Color(0xFFF59E0B), Color(0xFFB45309)],
    [Color(0xFF10B981), Color(0xFF065F46)],
  ];

  List<Color> get _colors {
    // Deterministic across runs (String.hashCode is not stable), so the
    // fallback colour never flickers between restarts.
    var hash = 0;
    for (final unit in book.id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _palettes[hash % _palettes.length];
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _colors,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              book.title,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 10,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              book.author,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                color: Colors.white70,
                fontSize: 9,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grid card used in the Shelf/Library screen.
class BookGridCard extends StatelessWidget {
  final ShelfBook book;
  final VoidCallback onTap;

  const BookGridCard({
    super.key,
    required this.book,
    required this.onTap,
  });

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
            child: BookCoverWidget(book: book.book, borderRadius: 8),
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
        ],
      ),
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

  static const List<Color> _spineColors = [
    Color(0xFF6C63FF),
    Color(0xFF1A1A2E),
    Color(0xFF2D6A4F),
    Color(0xFF8B5CF6),
    Color(0xFFE76F51),
    Color(0xFF457B9D),
    Color(0xFFE9C46A),
  ];

  Color get _color {
    var hash = 0;
    for (final unit in book.id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _spineColors[hash % _spineColors.length];
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(4),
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
              style: const TextStyle(
                color: Colors.white,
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
