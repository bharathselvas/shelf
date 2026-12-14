import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/theme/app_icons.dart';

/// The text plus optional page of a note or quote.
class BookTextDraft {
  final String text;
  final int? page;

  const BookTextDraft({required this.text, this.page});
}

/// Editor for a note or a quote.
///
/// Deliberately a plain multiline [TextField]: no rich-text dependency is
/// introduced, because a simple reliable editor is the right trade for personal
/// notes, and every new package would have to earn its place in the app.
///
/// The page field is optional and prefilled with the page the reader is on, so
/// pinning a note to "where I am" is one tap and can be cleared.
class BookContentEditorSheet extends StatefulWidget {
  final String title;
  final String label;
  final String hint;
  final int currentPage;

  /// Upper bound for the page field, when the book's length is known.
  final int? totalPages;

  final int minLines;
  final BookTextDraft? initial;

  const BookContentEditorSheet({
    super.key,
    required this.title,
    required this.label,
    required this.hint,
    required this.currentPage,
    this.totalPages,
    this.minLines = 4,
    this.initial,
  });

  @override
  State<BookContentEditorSheet> createState() => _BookContentEditorSheetState();
}

class _BookContentEditorSheetState extends State<BookContentEditorSheet> {
  late final TextEditingController _text;
  late final TextEditingController _page;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.initial?.text ?? '');
    final page = widget.initial?.page ?? widget.currentPage;
    _page = TextEditingController(text: page > 0 ? '$page' : '');
  }

  @override
  void dispose() {
    _text.dispose();
    _page.dispose();
    super.dispose();
  }

  /// Validation mirrored from the domain, so the Save button never produces a
  /// record the model would reject.
  String? get _problem {
    if (_text.text.trim().isEmpty) return 'Enter some text.';
    final raw = _page.text.trim();
    if (raw.isEmpty) return null;
    final page = int.tryParse(raw);
    if (page == null) return 'Enter a whole page number.';
    if (page < 0) return 'Page numbers cannot be negative.';
    if (widget.totalPages != null && page > widget.totalPages!) {
      return 'This book has ${widget.totalPages} pages.';
    }
    return null;
  }

  void _save() {
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final raw = _page.text.trim();
    Navigator.pop(
      context,
      BookTextDraft(
        text: _text.text.trim(),
        page: raw.isEmpty ? null : int.parse(raw),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(AppIcons.xmark),
                  tooltip: 'Cancel',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              widget.label,
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _text,
              autofocus: true,
              maxLines: widget.minLines,
              minLines: widget.minLines,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(hintText: widget.hint),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Text(
                  'Page',
                  style: AppTextStyles.sectionHeader.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: _page,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      hintText: 'optional',
                      hintStyle: AppTextStyles.bodyMedium.copyWith(
                        color: c.inkTertiary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Leave blank for a book-wide entry.',
                    style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    AppIcons.exclamationmarkCircle,
                    size: 16,
                    color: c.danger,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _error!,
                      style: AppTextStyles.bodySmall.copyWith(color: c.danger),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Save'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

/// Creates or edits a page bookmark.
class BookmarkEditorSheet extends StatefulWidget {
  final int currentPage;
  final int? totalPages;

  const BookmarkEditorSheet({
    super.key,
    required this.currentPage,
    this.totalPages,
  });

  @override
  State<BookmarkEditorSheet> createState() => _BookmarkEditorSheetState();
}

class _BookmarkEditorSheetState extends State<BookmarkEditorSheet> {
  late final TextEditingController _page;
  late final TextEditingController _label;
  String? _error;

  @override
  void initState() {
    super.initState();
    _page = TextEditingController(text: '${widget.currentPage}');
    _label = TextEditingController();
  }

  @override
  void dispose() {
    _page.dispose();
    _label.dispose();
    super.dispose();
  }

  String? get _problem {
    final page = int.tryParse(_page.text.trim());
    if (page == null) return 'Enter a page number.';
    if (page < 0) return 'Page numbers cannot be negative.';
    if (widget.totalPages != null && page > widget.totalPages!) {
      return 'This book has ${widget.totalPages} pages.';
    }
    return null;
  }

  void _save() {
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final label = _label.text.trim();
    Navigator.pop(context, (
      page: int.parse(_page.text.trim()),
      label: label.isEmpty ? null : label,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bookmark a page',
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'PAGE',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _page,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'LABEL (OPTIONAL)',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _label,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Why this page?'),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _error!,
                style: AppTextStyles.bodySmall.copyWith(color: c.danger),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Save bookmark'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

/// Editor for the reader's own rating and review.
///
/// [initialRating] is `0` for a book that has never been rated. The stars then
/// render unselected and Save stays disabled until the reader actually chooses
/// one: opening a new review already showing four filled stars would be the app
/// inventing an opinion on the reader's behalf, and a single stray tap would
/// silently persist a rating nobody gave.
class ReviewEditorSheet extends StatefulWidget {
  /// 1–5 for an existing rating, `0` when unrated.
  final int initialRating;
  final String? initialReview;

  const ReviewEditorSheet({
    super.key,
    required this.initialRating,
    this.initialReview,
  });

  @override
  State<ReviewEditorSheet> createState() => _ReviewEditorSheetState();
}

class _ReviewEditorSheetState extends State<ReviewEditorSheet> {
  late int _rating = widget.initialRating;
  late final TextEditingController _review = TextEditingController(
    text: widget.initialReview ?? '',
  );

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your rating',
              style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
            ),
            const SizedBox(height: AppSpacing.md),
            StarRating(
              rating: _rating,
              onChanged: (value) => setState(() => _rating = value),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'REVIEW (OPTIONAL)',
              style: AppTextStyles.sectionHeader.copyWith(
                color: c.inkSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _review,
              maxLines: 5,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'What did you think?',
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                // Nothing to save until a rating is actually chosen.
                onPressed: _rating < 1
                    ? null
                    : () => Navigator.pop(context, (
                        rating: _rating,
                        review: _review.text.trim(),
                      )),
                child: const Text('Save'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

/// A 1–5 star control.
///
/// Each star is a real button with its own label, so the rating is settable by
/// touch, by keyboard, and by a screen reader — a row of decorative stars
/// would be none of those.
class StarRating extends StatelessWidget {
  final int rating;

  /// When null the control is read-only (used to display a saved rating).
  final ValueChanged<int>? onChanged;

  final double size;

  const StarRating({
    super.key,
    required this.rating,
    this.onChanged,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var value = 1; value <= 5; value++)
          Semantics(
            button: onChanged != null,
            label: '$value ${value == 1 ? 'star' : 'stars'}',
            selected: value == rating,
            child: IconButton(
              onPressed: onChanged == null ? null : () => onChanged!(value),
              iconSize: size,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              tooltip: onChanged == null ? null : 'Rate $value out of 5',
              icon: Icon(
                value <= rating ? AppIcons.starFill : AppIcons.star,
                color: value <= rating ? c.wantTag : c.inkTertiary,
              ),
            ),
          ),
      ],
    );
  }
}
