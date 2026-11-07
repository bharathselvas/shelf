import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../session_display.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../app/state/shelf_state.dart';

/// A single historical session row with edit and delete actions.
///
/// The two actions are destructive-capable, so delete is confirmed by the
/// caller before it reaches the repository. The row shows only real recorded
/// data: the page range, the pages covered and the elapsed time, all derived
/// from the session's own fields.
class SessionHistoryList extends StatelessWidget {
  final List<ReadingSession> sessions;

  /// Shows the book title above each entry, for the cross-library history.
  final bool showBook;

  /// Invoked when the reader asks to edit a session. `null` hides the action —
  /// used by the per-book view on Book Details, where the running session must
  /// not be editable and each row is edited in place instead.
  final void Function(ReadingSession session)? onEdit;

  /// Invoked when the reader asks to delete a session. `null` hides the action.
  final Future<void> Function(ReadingSession session)? onDelete;

  const SessionHistoryList({
    super.key,
    required this.sessions,
    this.showBook = false,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (sessions.isEmpty) return const SizedBox.shrink();

    // Group consecutive sessions by calendar day, preserving the newest-first
    // order the repository returned. Grouping is done in the reader's local
    // zone, so a late-evening session is filed under the day it was read.
    final groups = <String, List<ReadingSession>>{};
    for (final session in sessions) {
      groups
          .putIfAbsent(
            formatSessionDay(session.startedAt.toLocal()),
            () => [],
          )
          .add(session);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in groups.keys) ...[
          Text(
            day.toUpperCase(),
            style: AppTextStyles.sectionHeader.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final session in groups[day]!)
            _SessionRow(
              session: session,
              showBook: showBook,
              onEdit: onEdit,
              onDelete: onDelete,
            ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  final ReadingSession session;
  final bool showBook;
  final void Function(ReadingSession session)? onEdit;
  final Future<void> Function(ReadingSession session)? onDelete;

  const _SessionRow({
    required this.session,
    required this.showBook,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shelf = ShelfScope.of(context);
    final book = shelf.bookById(session.bookId);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showBook)
                  Text(
                    book?.title ?? 'Removed book',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (showBook) const SizedBox(height: AppSpacing.xs),
                Text(
                  // The book's own page count is irrelevant here: these are the
                  // pages this session covered, and a book may have no known
                  // length at all.
                  'Pages ${formatSessionPageRange(session.startPage, session.endPage)}',
                  style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${formatSessionPages(session.pagesRead)} · '
                  '${formatSessionDuration(session.duration)}',
                  style: AppTextStyles.caption.copyWith(color: c.inkTertiary),
                ),
              ],
            ),
          ),
          if (onEdit != null || onDelete != null) _RowActions(
            title: book?.title ?? session.bookId,
            onEdit: onEdit == null
                ? null
                : () => onEdit!(session),
            onDelete: onDelete == null ? null : () => onDelete!(session),
          ),
        ],
      ),
    );
  }
}

/// Icon actions for one session row.
///
/// Both are icon-only, so each carries a tooltip *and* a semantic label — the
/// tooltip is not reachable by a screen reader, and the labels name the book so
/// two identical-looking rows are still distinguishable when read aloud.
class _RowActions extends StatelessWidget {
  final String title;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _RowActions({
    required this.title,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onEdit != null)
          IconButton(
            onPressed: onEdit,
            iconSize: 18,
            tooltip: 'Edit reading session for $title',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.edit_outlined),
          ),
        if (onDelete != null)
          IconButton(
            onPressed: onDelete,
            iconSize: 18,
            tooltip: 'Delete reading session for $title',
            color: context.c.danger,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.delete_outline),
          ),
      ],
    );
  }
}

/// The empty state for both history surfaces. Says there is nothing yet rather
/// than showing invented rows.
class EmptyReadingHistory extends StatelessWidget {
  final String message;

  const EmptyReadingHistory({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Column(
        children: [
          Icon(Icons.history_rounded, size: 40, color: c.inkTertiary),
          const SizedBox(height: AppSpacing.md),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
          ),
        ],
      ),
    );
  }
}
