import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/shelf_colors.dart';

/// One destination in the [ShelfTabBar].
class ShelfTabItem {
  const ShelfTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// The iOS tab bar: full width, translucent with a background blur, a hairline
/// along its top edge, and each destination as an icon over a short label in
/// the tint colour when selected.
///
/// With high contrast on, the bar is drawn opaque, because a blurred,
/// translucent surface under text is exactly what that setting asks to avoid.
class ShelfTabBar extends StatelessWidget {
  const ShelfTabBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<ShelfTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final highContrast = MediaQuery.highContrastOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: AppSpacing.hairline, color: c.border),
        SizedBox(
          height: AppSpacing.bottomNavHeight,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _TabButton(
                    item: items[i],
                    selected: i == currentIndex,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: bottomInset),
      ],
    );

    if (highContrast) return ColoredBox(color: c.sheet, child: content);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: ColoredBox(color: c.navigationGlass, child: content),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final ShelfTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final color = selected ? c.primary : c.navInactive;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // iOS keeps tab labels legible but does not let them grow without
        // bound: the bar has a fixed height, and Large Content Viewer is the
        // accessibility path for reading them bigger.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? item.activeIcon : item.icon,
                color: color,
                size: 25,
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
