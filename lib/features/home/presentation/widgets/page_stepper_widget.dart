import 'package:flutter/material.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';

/// The "Ended on page — [−] 221 [+]" row on the home screen.
/// Matches the Figma stepper component exactly.
class PageStepperWidget extends StatelessWidget {
  final String label;
  final int currentPage;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const PageStepperWidget({
    super.key,
    required this.label,
    required this.currentPage,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(12),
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
          _StepButton(icon: Icons.remove, onTap: onDecrement),
          const SizedBox(width: 16),
          Text(
            '$currentPage',
            maxLines: 1,
            style: AppTextStyles.headlineSmall.copyWith(
              color: c.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 16),
          _StepButton(icon: Icons.add, onTap: onIncrement),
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
    final isDecrement = icon == Icons.remove;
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
          decoration: BoxDecoration(
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: c.ink),
        ),
      ),
    );
  }
}
