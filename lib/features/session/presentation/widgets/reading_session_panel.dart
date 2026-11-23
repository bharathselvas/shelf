import 'package:flutter/material.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../app/state/active_reading_session.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../screens/reading_session_screen.dart';
import '../session_display.dart';

/// Start/stop control and live state for the reading session on one book.
///
/// Reads everything from the shared [ShelfState] by [bookId] so it is correct
/// wherever it is mounted. Renders nothing at all when the book is not on the
/// shelf, is already FINISHED, or the active backend has no session storage —
/// there is no action to offer in those cases, and no placeholder.
///
/// Deliberately no ticking timer: the panel shows when the session started and
/// the page reached so far, both exact, and the duration is computed from
/// timestamps once the session is recorded.
class ReadingSessionPanel extends StatelessWidget {
  final String bookId;

  const ReadingSessionPanel({super.key, required this.bookId});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    if (!shelf.sessionsSupported) return const SizedBox.shrink();

    final book = shelf.bookById(bookId);
    if (book == null || book.isFinished) return const SizedBox.shrink();

    final active = shelf.activeSession;
    if (active != null && active.bookId == bookId) {
      return _ActiveSessionCard(
        bookId: bookId,
        active: active,
        currentPage: book.currentPage,
      );
    }

    return _StartSessionButton(
      bookId: bookId,
      // A different book holds the single session slot; say so rather than
      // offering an action that can only fail.
      blockedBy: active == null ? null : shelf.bookById(active.bookId)?.title,
    );
  }
}

class _ActiveSessionCard extends StatelessWidget {
  final String bookId;
  final ActiveReadingSession active;
  final int currentPage;

  const _ActiveSessionCard({
    required this.bookId,
    required this.active,
    required this.currentPage,
  });

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final c = context.c;
    final pagesRead = active.pagesReadSoFar(currentPage);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.menu_book_rounded,
                size: 18,
                color: c.onPrimaryContainer,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Reading now',
                style: AppTextStyles.titleMedium.copyWith(
                  color: c.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _detail(
            'Started at',
            formatSessionClockTime(active.startedAt.toLocal()),
          ),
          _detail('Current page', '$currentPage'),
          _detail('Pages this session', formatSessionPages(pagesRead)),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReadingSessionScreen(bookId: bookId),
                ),
              ),
              icon: const Icon(Icons.open_in_full_rounded),
              label: const Text('Open Full Session'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => _endSession(context, shelf),
              style: ElevatedButton.styleFrom(
                backgroundColor: c.card,
                foregroundColor: c.onPrimaryContainer,
              ),
              child: Text(
                'End Session',
                style: AppTextStyles.headlineSmall.copyWith(
                  color: c.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A label/value row inside the active-session card.
  ///
  /// Uses the `primaryContainer` ink pair, not the page-level `inkSecondary`/
  /// `ink`: these rows sit on a tinted container, and borrowing the page tokens
  /// put body-coloured grey on a lavender fill at 4.19:1.
  static Widget _detail(String label, String value) => Builder(
    builder: (context) {
      final c = context.c;
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Row(
          children: [
            Text(
              label,
              style: AppTextStyles.bodyMedium.copyWith(
                color: c.onPrimaryContainerMuted,
              ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: c.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Future<void> _endSession(BuildContext context, ShelfState shelf) async {
    final messenger = ScaffoldMessenger.of(context);
    final ended = await shelf.endReadingSession();
    if (!ended) {
      // Nothing was saved — surface the reason instead of implying success.
      // `lastFailureMessage`, not `lastError?.toString()`: the start button
      // below already uses it, and reading `lastError` directly is how a raw
      // SQLite exception would end up in a snackbar.
      final message =
          shelf.lastFailureMessage ?? 'The reading session could not be saved.';
      messenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    messenger.showSnackBar(
      const SnackBar(content: Text('Reading session saved to history')),
    );
  }
}

class _StartSessionButton extends StatelessWidget {
  final String bookId;
  final String? blockedBy;

  const _StartSessionButton({required this.bookId, this.blockedBy});

  @override
  Widget build(BuildContext context) {
    final shelf = ShelfScope.of(context);
    final c = context.c;
    final blocked = blockedBy != null;
    final muted = c.inkTertiary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: blocked ? null : () => _start(context, shelf),
            icon: Icon(
              Icons.play_arrow_rounded,
              size: 18,
              color: blocked ? muted : c.primary,
            ),
            label: Text(
              'Start Reading Session',
              style: AppTextStyles.headlineSmall.copyWith(
                color: blocked ? muted : c.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (blocked) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'End the session for "$blockedBy" before starting another.',
            style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
          ),
        ],
      ],
    );
  }

  Future<void> _start(BuildContext context, ShelfState shelf) async {
    final started = await shelf.startReadingSession(bookId);
    if (!context.mounted) return;
    if (!started) {
      // `lastFailureMessage` renders a specific validation reason in plain
      // language, and falls back to a translated repository error. It never
      // shows a raw driver message.
      final message =
          shelf.lastFailureMessage ?? 'A reading session could not be started.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReadingSessionScreen(bookId: bookId),
      ),
    );
  }
}
