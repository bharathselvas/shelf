import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Semantic colour tokens for the Shelf UI.
///
/// A `ThemeExtension` rather than more `AppColors` constants, because the raw
/// palette in [AppColors] is *theme-agnostic*: `AppColors.textPrimary` is dark
/// ink, which is unreadable on a dark scaffold. Widgets must ask the active
/// theme for the role they need (`context.c.ink`) instead of naming a
/// light-mode constant, so a single definition here fixes a screen for both
/// brightnesses.
///
/// Registered by `AppTheme.light` / `AppTheme.dark`; [ShelfColors.of] falls
/// back to the light palette so a screen rendered outside a themed subtree (a
/// bare `MaterialApp` in a test, say) still gets readable colours rather than
/// throwing.
@immutable
class ShelfColors extends ThemeExtension<ShelfColors> {
  const ShelfColors({
    required this.brightness,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.onPrimary,
    required this.card,
    required this.cardMuted,
    required this.sheet,
    required this.border,
    required this.divider,
    required this.track,
    required this.primary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.readingTag,
    required this.readingTagBg,
    required this.finishedTag,
    required this.finishedTagBg,
    required this.wantTag,
    required this.wantTagBg,
    required this.danger,
    required this.dangerBg,
    required this.success,
    required this.successBg,
    required this.chartLine,
    required this.chartSecondary,
    required this.heatEmpty,
    required this.heatLow,
    required this.heatMid,
    required this.heatHigh,
    required this.heatMax,
    required this.navInactive,
    required this.coverFallbackInk,
  });

  /// The light palette. Matches the Figma-inspired light theme exactly.
  static const ShelfColors light = ShelfColors(
    brightness: Brightness.light,
    ink: AppColors.textPrimary,
    inkSecondary: AppColors.textSecondary,
    inkTertiary: AppColors.textTertiary,
    onPrimary: AppColors.textOnPrimary,
    card: AppColors.backgroundCard,
    cardMuted: AppColors.surfaceVariant,
    sheet: AppColors.surface,
    border: AppColors.border,
    divider: AppColors.divider,
    track: AppColors.progressTrack,
    primary: AppColors.primary,
    primaryContainer: AppColors.primaryLight,
    onPrimaryContainer: AppColors.primary,
    readingTag: AppColors.tagReading,
    readingTagBg: Color(0x1A6C63FF),
    finishedTag: Color(0xFF0F8A5F),
    finishedTagBg: Color(0x1A10B981),
    wantTag: Color(0xFFB45309),
    wantTagBg: Color(0x1AF59E0B),
    danger: AppColors.errorRed,
    dangerBg: AppColors.errorRedBg,
    success: AppColors.streak,
    successBg: AppColors.streakLight,
    chartLine: AppColors.analyticsLine,
    chartSecondary: AppColors.chartSecondary,
    heatEmpty: AppColors.heatEmpty,
    heatLow: AppColors.heatLow,
    heatMid: AppColors.heatMid,
    heatHigh: AppColors.heatHigh,
    heatMax: AppColors.heatMax,
    navInactive: AppColors.navInactive,
    coverFallbackInk: Colors.white,
  );

  /// The dark palette. Structure and type are identical to [light]; only the
  /// role values change, so no screen needs a visual redesign to be readable.
  static const ShelfColors dark = ShelfColors(
    brightness: Brightness.dark,
    ink: AppColors.textPrimaryDark,
    inkSecondary: AppColors.textSecondaryDark,
    inkTertiary: AppColors.textTertiaryDark,
    onPrimary: AppColors.textOnPrimary,
    card: AppColors.surfaceDark,
    cardMuted: AppColors.surfaceVariantDark,
    sheet: AppColors.surfaceDark,
    border: AppColors.borderDark,
    divider: AppColors.dividerDark,
    track: AppColors.progressTrackDark,
    primary: AppColors.chartSecondary,
    primaryContainer: Color(0xFF2C2A55),
    onPrimaryContainer: AppColors.chartSecondary,
    readingTag: AppColors.chartSecondary,
    readingTagBg: Color(0x2EBBB8FF),
    finishedTag: Color(0xFF6EE7B7),
    finishedTagBg: Color(0x2610B981),
    wantTag: Color(0xFFFCD34D),
    wantTagBg: Color(0x26F59E0B),
    danger: AppColors.errorRedDark,
    dangerBg: Color(0x33D32F2F),
    success: Color(0xFF6EE7B7),
    successBg: Color(0x2610B981),
    chartLine: AppColors.chartSecondary,
    chartSecondary: AppColors.activityLight,
    // In dark mode the scale has to run light-ward as intensity rises, or the
    // busiest days would read as the emptiest cells.
    heatEmpty: Color(0xFF2A2A33),
    heatLow: Color(0xFF3D3A7A),
    heatMid: Color(0xFF5550B5),
    heatHigh: Color(0xFF7A73E0),
    heatMax: Color(0xFFA9A2F2),
    navInactive: Color(0xFF6B6B78),
    coverFallbackInk: Colors.white,
  );

  final Brightness brightness;

  /// Primary body text. Always readable on [card]/scaffold.
  final Color ink;

  /// Supporting text: subtitles, labels, captions.
  final Color inkSecondary;

  /// De-emphasised text: hints, placeholders, overlines.
  final Color inkTertiary;

  /// Text drawn on top of [primary].
  final Color onPrimary;

  /// Raised surface: cards, list tiles, chart panels.
  final Color card;

  /// Recessed surface inside a card: input fills, segmented tracks, tracks.
  final Color cardMuted;

  /// Modal sheet / dialog background.
  final Color sheet;

  final Color border;
  final Color divider;

  /// Progress-bar and heatmap empty-cell track.
  final Color track;

  final Color primary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// Reading-status tag foregrounds and their tinted backgrounds.
  final Color readingTag;
  final Color readingTagBg;
  final Color finishedTag;
  final Color finishedTagBg;
  final Color wantTag;
  final Color wantTagBg;

  /// Destructive actions and error copy.
  final Color danger;
  final Color dangerBg;

  /// Positive outcomes (goals met, streaks).
  final Color success;
  final Color successBg;

  final Color chartLine;
  final Color chartSecondary;

  /// Heatmap intensity ramp, index 0 (no reading) to 4 (most reading).
  final Color heatEmpty;
  final Color heatLow;
  final Color heatMid;
  final Color heatHigh;
  final Color heatMax;

  final Color navInactive;

  /// Ink for the generated fallback book covers, which are always dark
  /// gradients in both themes.
  final Color coverFallbackInk;

  /// The heatmap ramp, lowest intensity first.
  List<Color> get heatScale => [
    heatEmpty,
    heatLow,
    heatMid,
    heatHigh,
    heatMax,
  ];

  /// The active theme's tokens, falling back to [light].
  static ShelfColors of(BuildContext context) =>
      Theme.of(context).extension<ShelfColors>() ?? light;

  @override
  ShelfColors copyWith({
    Brightness? brightness,
    Color? ink,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? onPrimary,
    Color? card,
    Color? cardMuted,
    Color? sheet,
    Color? border,
    Color? divider,
    Color? track,
    Color? primary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? readingTag,
    Color? readingTagBg,
    Color? finishedTag,
    Color? finishedTagBg,
    Color? wantTag,
    Color? wantTagBg,
    Color? danger,
    Color? dangerBg,
    Color? success,
    Color? successBg,
    Color? chartLine,
    Color? chartSecondary,
    Color? heatEmpty,
    Color? heatLow,
    Color? heatMid,
    Color? heatHigh,
    Color? heatMax,
    Color? navInactive,
    Color? coverFallbackInk,
  }) {
    return ShelfColors(
      brightness: brightness ?? this.brightness,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      onPrimary: onPrimary ?? this.onPrimary,
      card: card ?? this.card,
      cardMuted: cardMuted ?? this.cardMuted,
      sheet: sheet ?? this.sheet,
      border: border ?? this.border,
      divider: divider ?? this.divider,
      track: track ?? this.track,
      primary: primary ?? this.primary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      readingTag: readingTag ?? this.readingTag,
      readingTagBg: readingTagBg ?? this.readingTagBg,
      finishedTag: finishedTag ?? this.finishedTag,
      finishedTagBg: finishedTagBg ?? this.finishedTagBg,
      wantTag: wantTag ?? this.wantTag,
      wantTagBg: wantTagBg ?? this.wantTagBg,
      danger: danger ?? this.danger,
      dangerBg: dangerBg ?? this.dangerBg,
      success: success ?? this.success,
      successBg: successBg ?? this.successBg,
      chartLine: chartLine ?? this.chartLine,
      chartSecondary: chartSecondary ?? this.chartSecondary,
      heatEmpty: heatEmpty ?? this.heatEmpty,
      heatLow: heatLow ?? this.heatLow,
      heatMid: heatMid ?? this.heatMid,
      heatHigh: heatHigh ?? this.heatHigh,
      heatMax: heatMax ?? this.heatMax,
      navInactive: navInactive ?? this.navInactive,
      coverFallbackInk: coverFallbackInk ?? this.coverFallbackInk,
    );
  }

  @override
  ShelfColors lerp(ThemeExtension<ShelfColors>? other, double t) {
    if (other is! ShelfColors) return this;
    return t >= 0.5 ? other : this;
  }
}

/// The active theme's semantic colours, readable from any build context.
///
/// `context.c.ink` instead of `AppColors.textPrimary`: the extension name is
/// short because it appears on nearly every styled widget.
extension ShelfColorsContext on BuildContext {
  ShelfColors get c => ShelfColors.of(this);
}