import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book_extras.dart';
import '../../../session/presentation/session_display.dart';
import 'book_content_editor.dart';
import '../../../../core/theme/app_icons.dart';

/// The reader's own notes for one book.
class BookNotesSection extends StatelessWidget {
  final String bookId;
  final int currentPage;

  /// Upper bound for the page field, when the book's length is known. `null`
  /// for a book Google Books gave no page count for, in which case any page is
  /// accepted rather than inventing a length.
  final int? totalPages;

  final bool enabled;

  /// Notes, newest first. `null` while loading.
  final List<Note>? notes;

  final Future<void> Function(String bookId, String text, int? page) onAdd;
  final Future<void> Function(String id, String text, int? page) onEdit;
  final Future<void> Function(String id) onDelete;

  const BookNotesSection({
    super.key,
    required this.bookId,
    required this.currentPage,
    required this.totalPages,
    required this.enabled,
    required this.notes,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return _ContentSection(
      title: 'NOTES',
      icon: AppIcons.docText,
      count: notes?.length ?? 0,
      emptyMessage:
          'No notes yet. Jot down a thought or a quote you want to '
          'remember.',
      actionLabel: 'Add note',
      onAction: enabled
          ? () => _openEditor(
              context,
              currentPage: currentPage,
              totalPages: totalPages,
              onSubmit: (text, page) => onAdd(bookId, text, page),
            )
          : null,
      child: notes == null || notes!.isEmpty
          ? null
          : Column(
              children: [
                for (final note in notes!)
                  _NoteRow(
                    note: note,
                    onEdit: enabled
                        ? () => _openEditor(
                            context,
                            currentPage: currentPage,
                            totalPages: totalPages,
                            existing: BookTextDraft(
                              text: note.text,
                              page: note.page,
                            ),
                            onSubmit: (text, page) =>
                                onEdit(note.id, text, page),
                          )
                        : null,
                    onDelete: enabled ? () => onDelete(note.id) : null,
                  ),
              ],
            ),
    );
  }
}

/// Page bookmarks for one book.
class BookBookmarksSection extends StatelessWidget {
  final String bookId;
  final int currentPage;
  final int? totalPages;

  /// False on a backend that stores no bookmarks.
  final bool enabled;

  final List<Bookmark>? bookmarks;
  final Future<void> Function(String bookId, int page, String? label) onAdd;
  final Future<void> Function(String id) onDelete;

  const BookBookmarksSection({
    super.key,
    required this.bookId,
    required this.currentPage,
    required this.totalPages,
    required this.enabled,
    required this.bookmarks,
    required this.onAdd,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    // Ascending by page: the reader is looking for a place in the book, not a
    // reverse-chronological feed.
    final sorted = bookmarks == null
        ? null
        : (List<Bookmark>.of(bookmarks!)
            ..sort((a, b) => a.page.compareTo(b.page)));

    return _ContentSection(
      title: 'BOOKMARKS',
      icon: AppIcons.bookmark,
      count: sorted?.length ?? 0,
      emptyMessage: 'No bookmarks yet.',
      actionLabel: 'Bookmark this page',
      onAction: enabled
          ? () => _openBookmarkSheet(context, currentPage, totalPages)
          : null,
      child: sorted == null || sorted.isEmpty
          ? null
          : Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final bookmark in sorted)
                  _Chip(
                    label: bookmark.label == null
                        ? 'p. ${bookmark.page}'
                        : 'p. ${bookmark.page} · ${bookmark.label}',
                    icon: AppIcons.bookmarkFill,
                    onDelete: enabled ? () => onDelete(bookmark.id) : null,
                    deleteTooltip: 'Remove bookmark on page ${bookmark.page}',
                  ),
              ],
            ),
    );
  }

  Future<void> _openBookmarkSheet(
    BuildContext context,
    int currentPage,
    int? totalPages,
  ) async {
    final result = await showModalBottomSheet<({int page, String? label})>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          BookmarkEditorSheet(currentPage: currentPage, totalPages: totalPages),
    );
    if (result != null) await onAdd(bookId, result.page, result.label);
  }
}

/// Quotes the reader saved by hand.
class BookQuotesSection extends StatelessWidget {
  final String bookId;
  final int currentPage;

  /// Upper bound for the page field, when the book's length is known.
  final int? totalPages;

  final bool enabled;

  final List<Quote>? quotes;
  final Future<void> Function(String bookId, String text, int? page) onAdd;
  final Future<void> Function(String id, String text, int? page) onEdit;
  final Future<void> Function(String id) onDelete;

  const BookQuotesSection({
    super.key,
    required this.bookId,
    required this.currentPage,
    required this.totalPages,
    required this.enabled,
    required this.quotes,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return _ContentSection(
      title: 'QUOTES',
      icon: AppIcons.quoteBubbleFill,
      count: quotes?.length ?? 0,
      emptyMessage: 'No quotes saved. Add the lines you want to keep.',
      actionLabel: 'Add quote',
      onAction: enabled
          ? () => _openEditor(
              context,
              currentPage: currentPage,
              totalPages: totalPages,
              title: 'Add quote',
              label: 'Quote',
              hint: 'Type or paste the quote…',
              minLines: 3,
              onSubmit: (text, page) => onAdd(bookId, text, page),
            )
          : null,
      child: quotes == null || quotes!.isEmpty
          ? null
          : Column(
              children: [
                for (final quote in quotes!)
                  _QuoteRow(
                    quote: quote,
                    onEdit: enabled
                        ? () => _openEditor(
                            context,
                            currentPage: currentPage,
                            totalPages: totalPages,
                            title: 'Edit quote',
                            label: 'Quote',
                            hint: 'Type or paste the quote…',
                            minLines: 3,
                            existing: BookTextDraft(
                              text: quote.text,
                              page: quote.page,
                            ),
                            onSubmit: (text, page) =>
                                onEdit(quote.id, text, page),
                          )
                        : null,
                    onDelete: enabled ? () => onDelete(quote.id) : null,
                  ),
              ],
            ),
    );
  }
}

/// Opens the note/quote editor and hands the saved draft to [onSubmit].
///
/// Shared by the notes and quotes sections: they are the same editor with
/// different copy, so they share the plumbing too instead of keeping two
/// near-identical copies that can drift apart.
///
/// [totalPages] goes straight through so the editor can refuse a page past the
/// end of a book whose length Google Books reported. A book with no known length
/// passes `null` and accepts any page — the app never invents a page count.
Future<void> _openEditor(
  BuildContext context, {
  required int currentPage,
  required int? totalPages,
  required Future<void> Function(String text, int? page) onSubmit,
  BookTextDraft? existing,
  String title = 'Note',
  String label = 'Note',
  String hint = 'Write your note\u2026',
  int minLines = 4,
}) async {
  final result = await showModalBottomSheet<BookTextDraft>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    builder: (_) => BookContentEditorSheet(
      title: title,
      label: label,
      hint: hint,
      currentPage: currentPage,
      totalPages: totalPages,
      minLines: minLines,
      initial: existing,
    ),
  );
  if (result != null) await onSubmit(result.text, result.page);
}

/// Shared chrome for the four per-book content sections.
class _ContentSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final int count;
  final String emptyMessage;
  final String actionLabel;
  final VoidCallback? onAction;
  final Widget? child;

  const _ContentSection({
    required this.title,
    required this.icon,
    required this.count,
    required this.emptyMessage,
    required this.actionLabel,
    required this.onAction,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wraps rather than overflowing: at large text sizes the action drops
        // below the title instead of running off the edge.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: c.inkSecondary),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  title,
                  style: AppTextStyles.sectionHeader.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '$count',
                    style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                  ),
                ],
              ],
            ),
            if (onAction != null)
              TextButton.icon(
                onPressed: onAction,
                icon: Icon(AppIcons.add, size: 15, color: c.primary),
                label: Text(
                  actionLabel,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        if (child == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              emptyMessage,
              style: AppTextStyles.bodySmall.copyWith(color: c.inkTertiary),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: child,
          ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}

class _NoteRow extends StatelessWidget {
  final Note note;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _NoteRow({required this.note, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (note.isPinnedToPage)
                _Chip(label: 'p. ${note.page}', icon: AppIcons.bookmarkFill),
              const Spacer(),
              if (onEdit != null)
                IconButton(
                  onPressed: onEdit,
                  iconSize: 16,
                  tooltip: 'Edit note',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(AppIcons.pencil),
                ),
              if (onDelete != null)
                IconButton(
                  onPressed: onDelete,
                  iconSize: 16,
                  tooltip: 'Delete note',
                  color: c.danger,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(AppIcons.trash),
                ),
            ],
          ),
          Text(
            note.text,
            style: AppTextStyles.bodyLarge.copyWith(color: c.ink),
          ),
          const SizedBox(height: 2),
          Text(
            formatSessionDay(note.createdAt.toLocal()),
            style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
          ),
        ],
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  final Quote quote;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _QuoteRow({required this.quote, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.bookDetailSurface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '“',
                style: AppTextStyles.editorialTitle.copyWith(
                  color: c.primary,
                  fontSize: 40,
                  height: 1,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  quote.text,
                  style: AppTextStyles.editorialTitle.copyWith(
                    color: c.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w400,
                    fontStyle: FontStyle.italic,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              if (quote.page != null)
                Text(
                  'p. ${quote.page}',
                  style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                ),
              const Spacer(),
              if (onEdit != null)
                IconButton(
                  onPressed: onEdit,
                  iconSize: 16,
                  tooltip: 'Edit quote',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(AppIcons.pencil),
                ),
              if (onDelete != null)
                IconButton(
                  onPressed: onDelete,
                  iconSize: 16,
                  tooltip: 'Delete quote',
                  color: c.danger,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(AppIcons.trash),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onDelete;
  final String? deleteTooltip;

  const _Chip({
    required this.label,
    required this.icon,
    this.onDelete,
    this.deleteTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      decoration: BoxDecoration(
        color: c.cardMuted,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c.primary),
          const SizedBox(width: 4),
          Text(label, style: AppTextStyles.caption.copyWith(color: c.ink)),
          if (onDelete != null)
            IconButton(
              onPressed: onDelete,
              iconSize: 12,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: EdgeInsets.zero,
              tooltip: deleteTooltip ?? 'Remove',
              color: c.inkTertiary,
              icon: const Icon(AppIcons.xmark),
            ),
        ],
      ),
    );
  }
}
