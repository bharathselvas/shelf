import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';

import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/theme/app_icons.dart';

/// The "Ended on page — [−] 221 [+]" row on the home screen.
/// Matches the Figma stepper component exactly.
class PageStepperWidget extends StatelessWidget {
  final String label;
  final int currentPage;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  /// When given, tapping the number lets the reader type a page.
  final VoidCallback? onTapValue;

  const PageStepperWidget({
    super.key,
    required this.label,
    required this.currentPage,
    required this.onDecrement,
    required this.onIncrement,
    this.onTapValue,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        children: [
          Flexible(
            flex: 2,
            fit: FlexFit.loose,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMedium.copyWith(
                color: c.inkSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          const Spacer(),
          _StepButton(icon: AppIcons.minus, onTap: onDecrement),
          const SizedBox(width: 16),
          Semantics(
            button: onTapValue != null,
            label: '$label, $currentPage',
            hint: onTapValue == null ? null : 'Type a page',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: onTapValue,
              child: Text(
                '$currentPage',
                maxLines: 1,
                style: AppTextStyles.headlineSmall.copyWith(
                  color: onTapValue == null ? c.ink : c.primary,
                  fontWeight: FontWeight.w600,
                  decoration: onTapValue == null
                      ? null
                      : TextDecoration.underline,
                  decorationColor: c.primary.withValues(alpha: 0.4),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          _StepButton(icon: AppIcons.add, onTap: onIncrement),
        ],
      ),
    );
  }
}

/// Icon-only step button. 32px is below the 44/48 minimum touch target, so it
/// wraps an [IconButton] with a transparent padded hit area rather than a bare
/// [GestureDetector] (which also exposed no semantics).
class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _StepButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final isDecrement = icon == AppIcons.minus;
    return Semantics(
      button: true,
      label: isDecrement ? 'Previous page' : 'Next page',
      child: IconButton(
        onPressed: onTap,
        iconSize: 18,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.zero,
        icon: Container(
          width: 32,
          height: 32,
          // iOS stepper half: a quiet filled pill with a tinted glyph.
          decoration: BoxDecoration(
            color: c.cardMuted,
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: Icon(icon, size: 18, color: c.primary),
        ),
      ),
    );
  }
}
