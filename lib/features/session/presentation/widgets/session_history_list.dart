import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../../../../core/widgets/shelf_grouped_list.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../session_display.dart';
import '../../../../domain/models/reading_session.dart';
import '../../../../app/state/shelf_state.dart';
import '../../../../core/theme/app_icons.dart';

/// A reader's sessions as iOS grouped lists, one section per day: tap a row
/// to edit it, swipe left to delete it.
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
    if (sessions.isEmpty) return const SizedBox.shrink();

    // Group consecutive sessions by calendar day, preserving the newest-first
    // order the repository returned. Grouping is done in the reader's local
    // zone, so a late-evening session is filed under the day it was read.
    final groups = <String, List<ReadingSession>>{};
    for (final session in sessions) {
      groups
          .putIfAbsent(formatSessionDay(session.startedAt.toLocal()), () => [])
          .add(session);
    }

    // One inset-grouped section per day, as iOS lists dated entries.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in groups.keys)
          ShelfGroupedSection(
            header: day,
            margin: const EdgeInsets.only(bottom: AppSpacing.lg),
            children: [
              for (final session in groups[day]!)
                _SessionRow(
                  session: session,
                  showBook: showBook,
                  onEdit: onEdit,
                  onDelete: onDelete,
                ),
            ],
          ),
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
    final title = book?.title ?? 'Removed book';
    final edit = onEdit == null ? null : () => onEdit!(session);
    final delete = onDelete;

    Widget row = InkWell(
      onTap: edit,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md - 1,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showBook)
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyLarge.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    // The book's own page count is irrelevant here: these are
                    // the pages this session covered, and a book may have no
                    // known length at all.
                    'Pages ${formatSessionPageRange(session.startPage, session.endPage)}',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: showBook ? c.inkSecondary : c.ink,
                    ),
                  ),
                  Text(
                    '${formatSessionPages(session.pagesRead)} · '
                    '${formatSessionDuration(session.duration)}',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: c.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
            if (edit != null)
              Icon(AppIcons.chevronRight, size: 18, color: c.inkTertiary),
          ],
        ),
      ),
    );

    // Edit and Delete are reachable without the gestures: screen readers get
    // them as named custom actions on the row.
    row = Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: 'Edit reading session for $title'): ?edit,
        if (delete != null)
          CustomSemanticsAction(
            label: 'Delete reading session for $title',
          ): () =>
              delete(session),
      },
      child: row,
    );

    if (delete == null) return row;
    // Swipe left to delete, as in iOS lists. The caller confirms and reloads,
    // so the row never removes itself: a declined or failed delete must leave
    // it exactly where it was.
    return Dismissible(
      key: ValueKey('session-${session.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await delete(session);
        return false;
      },
      background: ColoredBox(
        color: c.danger,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.xl),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(AppIcons.trash, color: Colors.white, size: 20),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'Delete',
                  style: AppTextStyles.labelLarge.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
      child: row,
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
          Icon(AppIcons.clock, size: 40, color: c.inkTertiary),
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
