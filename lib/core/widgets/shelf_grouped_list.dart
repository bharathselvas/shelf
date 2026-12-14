import 'package:flutter/material.dart';

import '../constants/app_spacing.dart';
import '../theme/app_icons.dart';
import '../theme/app_text_styles.dart';
import '../theme/shelf_colors.dart';

/// An iOS inset-grouped table section: an optional small header, rows on a
/// rounded cell background separated by inset hairlines, and an optional
/// footnote beneath — the look of the Settings app.
class ShelfGroupedSection extends StatelessWidget {
  const ShelfGroupedSection({
    super.key,
    this.header,
    this.footer,
    required this.children,
    this.margin = const EdgeInsets.fromLTRB(
      AppSpacing.screenPadding,
      AppSpacing.sm,
      AppSpacing.screenPadding,
      AppSpacing.xl,
    ),
  });

  final String? header;
  final String? footer;
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Padding(
            // iOS separators start where the row's text starts.
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.lg),
            child: Container(height: AppSpacing.hairline, color: c.border),
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm - 2,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  header!.toUpperCase(),
                  style: AppTextStyles.sectionHeader.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
              ),
            ),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.card),
            child: Material(
              color: c.card,
              child: Column(mainAxisSize: MainAxisSize.min, children: rows),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.sm - 2,
                AppSpacing.lg,
                0,
              ),
              child: Text(
                footer!,
                style: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

/// One row of a [ShelfGroupedSection]: an optional leading glyph on a coloured
/// rounded square (as in iOS Settings), a title with optional subtitle, and a
/// trailing value, checkmark or disclosure chevron.
class ShelfGroupedRow extends StatelessWidget {
  const ShelfGroupedRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.value,
    this.valueColor,
    this.trailing,
    this.chevron = false,
    this.checked = false,
    this.destructive = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;

  /// A right-aligned secondary value, as in "Version  1.0.0".
  final String? value;

  /// Tints [value] when it is an action rather than a fact.
  final Color? valueColor;
  final Widget? trailing;

  /// Shows a disclosure chevron: the row navigates somewhere.
  final bool chevron;

  /// Shows a tinted checkmark: the row is the selected option.
  final bool checked;

  /// Renders the title in the destructive red.
  final bool destructive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final titleColor = destructive ? c.danger : c.ink;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTap),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md - 1,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 29,
                height: 29,
                decoration: BoxDecoration(
                  color: iconColor ?? c.primary,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: AppSpacing.md),
            ],
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyLarge.copyWith(color: titleColor),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        subtitle!,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: AppSpacing.sm),
              // A tight slot, so the value hugs the trailing edge and wraps
              // rather than pushing the title off screen at large text sizes.
              Flexible(
                flex: 2,
                fit: FlexFit.tight,
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  style: AppTextStyles.bodyLarge.copyWith(
                    color: valueColor ?? c.inkSecondary,
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing!,
            ],
            if (checked) ...[
              const SizedBox(width: AppSpacing.sm),
              Icon(AppIcons.checkmark, size: 20, color: c.primary),
            ],
            if (chevron) ...[
              const SizedBox(width: AppSpacing.xs),
              Icon(AppIcons.chevronRight, size: 18, color: c.inkTertiary),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return Semantics(container: true, child: row);
    return Semantics(
      button: true,
      selected: checked,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}
