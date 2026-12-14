import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../constants/app_spacing.dart';
import '../platform/haptics.dart';
import '../theme/app_text_styles.dart';
import '../theme/shelf_colors.dart';

/// An iOS segmented control that never truncates a label.
///
/// When every label fits in an equal-width segment at the reader's text size,
/// this is a [CupertinoSlidingSegmentedControl]. When one does not (a narrow
/// phone, a long label, or a large accessibility text size), the same choices
/// are laid out as a wrapping row of pill buttons instead, so every option is
/// still fully readable and tappable. A clipped word reads as a broken screen.
class ShelfSegmented<T extends Object> extends StatelessWidget {
  const ShelfSegmented({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.proportional = true,
  });

  /// Segments sized to their labels (good for labels of very different
  /// lengths), or all equal (iOS's default, right for short peers such as
  /// Week · Month · Year).
  final bool proportional;

  final List<T> values;
  final String Function(T value) labelOf;
  final T selected;
  final ValueChanged<T> onChanged;

  static final TextStyle _style = AppTextStyles.bodySmall.copyWith(
    fontWeight: FontWeight.w600,
  );

  /// Cupertino's minimum padding either side of a segment's label, and the
  /// control's own outer inset plus separators.
  static const double _segmentPadding = 10;
  static const double _chrome = 6 + 4;

  /// Whether every label fits on one line in a proportional-width segment.
  bool _fits(BuildContext context, double maxWidth) {
    final scaler = MediaQuery.textScalerOf(context);
    var total = 0.0;
    var widest = 0.0;
    for (final value in values) {
      final painter = TextPainter(
        text: TextSpan(text: labelOf(value), style: _style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final segment = painter.width + _segmentPadding * 2;
      total += segment;
      if (segment > widest) widest = segment;
    }
    final needed = _chrome + (proportional ? total : widest * values.length);
    // Cupertino's control is a fixed 28pt tall; beyond ~1.35x the text no
    // longer fits it vertically either.
    return needed <= maxWidth && scaler.scale(13) <= 18;
  }

  void _select(T value) {
    if (value == selected) return;
    Haptics.selection();
    onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_fits(context, constraints.maxWidth)) {
          return SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<T>(
              groupValue: selected,
              proportionalWidth: proportional,
              backgroundColor: c.cardMuted,
              thumbColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF636366)
                  : Colors.white,
              onValueChanged: (value) {
                if (value != null) _select(value);
              },
              children: {
                for (final value in values)
                  value: Semantics(
                    button: true,
                    selected: value == selected,
                    child: Text(
                      labelOf(value),
                      maxLines: 1,
                      style: _style.copyWith(color: c.ink),
                    ),
                  ),
              },
            ),
          );
        }
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final value in values)
              _Pill(
                label: labelOf(value),
                selected: value == selected,
                onTap: () => _select(value),
              ),
          ],
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.primary : c.cardMuted,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.minTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md + 2,
                vertical: AppSpacing.sm,
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: ShelfSegmented._style.copyWith(
                    color: selected ? c.onPrimary : c.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
