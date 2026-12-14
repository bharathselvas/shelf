import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/theme/app_icons.dart';

/// The one way Shelf says "this did not load".
///
/// Analytics, Reading History and Goals each grew their own copy of this
/// panel. Three identical private widgets is three places to forget an
/// accessibility label, and it is how they drifted: two of them had no
/// [Semantics] wrapper and one lost its retry button.
///
/// The wording rule this widget exists to enforce: a *failed read* must never
/// be rendered as a *zero*. "0 sessions", "No goals set yet" and "0 day streak"
/// are confident claims about the reader's data, and they are all wrong when
/// the database simply could not be read. Every screen that can fail to load
/// shows this instead, with a retry that re-runs the exact query that failed.
class LoadFailure extends StatelessWidget {
  /// What could not be loaded, e.g. "Your reading history could not be
  /// loaded." Passed in rather than derived, because the honest sentence
  /// depends on what the screen was trying to read.
  final String message;

  /// Re-runs the failed read. Always provided: a failure the reader cannot act
  /// on is only slightly better than a silent failure.
  final VoidCallback onRetry;

  /// Centred by default for a whole-screen failure; `false` drops the centre
  /// and the generous padding for use inside a card or a stat row.
  final bool centered;

  const LoadFailure({
    super.key,
    required this.message,
    required this.onRetry,
    this.centered = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: centered
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: [
        Icon(AppIcons.exclamationmarkCircle, size: 40, color: c.inkTertiary),
        const SizedBox(height: AppSpacing.md),
        Text(
          message,
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    );

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenPadding,
          vertical: AppSpacing.xl,
        ),
        child: Semantics(liveRegion: true, child: content),
      ),
    );
  }
}

/// The inline variant of [LoadFailure]: a danger-coloured line for a panel
/// that could not be read, where replacing the whole panel with an error card
/// would be more disruptive than saying plainly what is missing.
///
/// Deliberately has **no** retry button. These sit inside panels that refetch
/// on every shelf revision, so the recovery is automatic and a button here
/// would only invite a reader to wonder why one panel retries and another
/// does not.
class InlineLoadFailure extends StatelessWidget {
  final String message;

  const InlineLoadFailure({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppIcons.exclamationmarkCircle, size: 16, color: c.danger),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(color: c.danger),
            ),
          ),
        ],
      ),
    );
  }
}
