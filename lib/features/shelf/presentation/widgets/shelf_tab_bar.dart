import 'package:flutter/material.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';

/// The "All · Reading · Finished · Want to Read" tab bar on the shelf screen.
/// Matches Figma: underline-style active indicator, no background pill.
///
/// The four labels and the sort control do not fit on a 354dp phone. The strip
/// used to be a horizontally scrolling row, which cut a label mid-word ("Fir")
/// beside the sort control — a clipped word that read as a rendering fault
/// rather than as something the reader could scroll. The labels now wrap onto a
/// second row instead, so every filter is fully readable and nothing is cut.
class ShelfTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  const ShelfTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
  });

  /// Gap between the labels.
  static const double spacing = AppSpacing.xl;

  /// The width the labels need to sit on a single line, at the reader's
  /// current text scale.
  ///
  /// Measured with each label's own weight, so the answer is exact rather
  /// than an estimate. The caller uses it to decide whether the sort control
  /// can share the row; keeping the measurement beside the rendering stops
  /// the two from drifting apart.
  static double naturalWidth(
    BuildContext context,
    List<String> tabs,
    int selectedIndex,
  ) {
    var total = 0.0;
    for (var i = 0; i < tabs.length; i++) {
      total += _measure(
        context,
        tabs[i],
        _labelStyle(selected: i == selectedIndex),
      );
      if (i < tabs.length - 1) total += spacing;
    }
    return total;
  }

  static TextStyle _labelStyle({required bool selected}) => AppTextStyles
      .titleMedium
      .copyWith(fontWeight: selected ? FontWeight.w600 : FontWeight.w400);

  static double _measure(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // The strip carries its own left inset, matching the sort control's own
    // right inset — the row they sit in is not padded.
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.screenPadding),
      child: Wrap(
        // A row of the four labels fits comfortably on a normal phone; it is
        // only the narrowest ones that need a second row.
        spacing: spacing,
        runSpacing: 0,
        children: List.generate(tabs.length, (i) {
          final isSelected = i == selectedIndex;
          return InkWell(
            onTap: () => onTabSelected(i),
            borderRadius: BorderRadius.circular(AppRadii.sm),
            child: Container(
              padding: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isSelected ? c.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                tabs[i],
                style: _labelStyle(selected: isSelected)
                    .copyWith(color: isSelected ? c.primary : c.inkSecondary),
              ),
            ),
          );
        }),
      ),
    );
  }
}
