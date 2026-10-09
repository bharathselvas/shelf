import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/reading_session.dart';
import '../session_display.dart';

/// Renders persisted reading sessions newest-first.
///
/// Every figure shown comes from the stored session: the page range and page
/// count from the pages recorded when it ended, and the duration from its own
/// timestamps. Nothing is recomputed from the book's current progress, so a
/// session never appears to change because reading has moved on.
///
/// A session whose book is no longer on the shelf still renders (from its own
/// recorded data) rather than crashing or being hidden — history is its own
/// record.
class SessionHistoryList extends StatelessWidget {
  final List<ReadingSession> sessions;

  /// Shows the book title above each entry, for the cross-library history.
  final bool showBook;

  const SessionHistoryList({
    super.key,
    required this.sessions,
    this.showBook = false,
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
            _SessionRow(session: session, showBook: showBook),
          const SizedBox(height: AppSpacing.lg),
        ],
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  final ReadingSession session;
  final bool showBook;

  const _SessionRow({required this.session, required this.showBook});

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
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: c.inkSecondary,
                  ),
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
        ],
      ),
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
          Icon(
            Icons.history_rounded,
            size: 40,
            color: c.inkTertiary,
          ),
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