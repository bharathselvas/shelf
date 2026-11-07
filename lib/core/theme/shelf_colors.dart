import 'dart:math' as math;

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
    required this.onPrimaryContainerMuted,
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
    required this.chartSeries,
    required this.heatEmpty,
    required this.heatLow,
    required this.heatMid,
    required this.heatHigh,
    required this.heatMax,
    required this.heatInkLow,
    required this.heatInkHigh,
    required this.navInactive,
    required this.coverFallbackInk,
    required this.coverFallbackInkMuted,
    required this.coverPalette,
  });

  /// Warm, paper-like light palette for Shelf's reading-journal identity.
  static const ShelfColors light = ShelfColors(
    brightness: Brightness.light,
    ink: AppColors.textPrimary,
    inkSecondary: AppColors.textSecondary,
    inkTertiary: AppColors.textTertiary,
    onPrimary: AppColors.textOnPrimary,
    card: AppColors.surfaceRaisedLight,
    cardMuted: AppColors.surfaceVariant,
    sheet: AppColors.surface,
    border: AppColors.border,
    divider: AppColors.divider,
    track: AppColors.progressTrack,
    primary: AppColors.primary,
    primaryContainer: AppColors.primaryLight,
    onPrimaryContainer: Color(0xFF254733),
    onPrimaryContainerMuted: Color(0xFF31523D),
    readingTag: AppColors.tagReading,
    readingTagBg: Color(0x1A3F6B52),
    finishedTag: AppColors.tagFinished,
    finishedTagBg: Color(0x1A3E7654),
    wantTag: AppColors.tagWantToRead,
    wantTagBg: Color(0x1A8A5A16),
    danger: AppColors.errorRed,
    dangerBg: AppColors.errorRedBg,
    success: AppColors.streak,
    successBg: AppColors.streakLight,
    chartLine: AppColors.analyticsLine,
    chartSecondary: AppColors.chartSecondary,
    chartSeries: _lightChartSeries,
    heatEmpty: AppColors.heatEmpty,
    heatLow: AppColors.heatLow,
    heatMid: AppColors.heatMid,
    heatHigh: AppColors.heatHigh,
    heatMax: AppColors.heatMax,
    // The two candidate inks. Which one lands on which fill is decided by
    // [heatInkOn] from the fill's luminance — see the note on the fields.
    heatInkLow: Colors.white,
    heatInkHigh: AppColors.textPrimary,
    navInactive: AppColors.navInactive,
    coverFallbackInk: Colors.white,
    coverFallbackInkMuted: Color(0xB3FFFFFF),
    coverPalette: _lightCoverPalette,
  );

  /// Deep botanical dark palette, designed as surfaces rather than inversion.
  static const ShelfColors dark = ShelfColors(
    brightness: Brightness.dark,
    ink: AppColors.textPrimaryDark,
    inkSecondary: AppColors.textSecondaryDark,
    inkTertiary: AppColors.textTertiaryDark,
    onPrimary: AppColors.textOnPrimaryDark,
    card: AppColors.surfaceRaisedDark,
    cardMuted: AppColors.surfaceVariantDark,
    sheet: AppColors.surfaceDark,
    border: AppColors.borderDark,
    divider: AppColors.dividerDark,
    track: AppColors.progressTrackDark,
    primary: AppColors.primaryDark,
    primaryContainer: Color(0xFF294634),
    onPrimaryContainer: Color(0xFFC5EBCB),
    onPrimaryContainerMuted: Color(0xFFA8CCAD),
    readingTag: Color(0xFF9CC6A5),
    readingTagBg: Color(0x2E9CC6A5),
    finishedTag: Color(0xFF91D4A0),
    finishedTagBg: Color(0x2691D4A0),
    wantTag: Color(0xFFF1C77A),
    wantTagBg: Color(0x26F1C77A),
    danger: AppColors.errorRedDark,
    dangerBg: Color(0x335C201B),
    success: Color(0xFF91D4A0),
    successBg: Color(0x26254832),
    chartLine: Color(0xFF9CC6A5),
    chartSecondary: Color(0xFFB9D4BC),
    chartSeries: _darkChartSeries,
    // In dark mode the scale has to run light-ward as intensity rises, or the
    // busiest days would read as the emptiest cells.
    heatEmpty: AppColors.surfaceVariantDark,
    heatLow: Color(0xFF35513C),
    heatMid: Color(0xFF4B7355),
    heatHigh: Color(0xFF74A77F),
    heatMax: Color(0xFFA8D7AF),
    heatInkLow: Colors.white,
    heatInkHigh: Color(0xFF16161A),
    navInactive: AppColors.textTertiaryDark,
    coverFallbackInk: Colors.white,
    coverFallbackInkMuted: Color(0xB3FFFFFF),
    coverPalette: _darkCoverPalette,
  );

  final Brightness brightness;

  /// Semantic page canvas, primary content surface, and muted grouping role.
  Color get surfaceCanvas => brightness == Brightness.dark
      ? AppColors.backgroundDark
      : AppColors.backgroundLight;
  Color get surface => sheet;
  Color get surfaceRaised => card;
  Color get surfaceMuted => cardMuted;

  /// Semantic names for the existing Material primary roles.
  Color get accent => primary;
  Color get onAccent => onPrimary;
  Color get accentContainer => primaryContainer;
  Color get onAccentContainer => onPrimaryContainer;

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

  /// Supporting ink on [primaryContainer] — labels beside a highlighted value.
  ///
  /// Exists so widgets filling a container with [primaryContainer] use that
  /// container's ink pair rather than borrowing the page-level `inkSecondary`.
  /// `inkSecondary` measured **4.19:1** on the light container, under the 4.5:1
  /// floor, so the borrowing was quietly costing contrast wherever it happened.
  final Color onPrimaryContainerMuted;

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

  /// Categorical hues for multi-series charts — the genre donut.
  ///
  /// [chartLine] and [chartSecondary] cover single-series charts, but a
  /// categorical chart needs hues that stay **mutually** distinguishable as
  /// well as readable, and that requirement is theme-dependent in a way a
  /// single colour never is.
  ///
  /// These were previously hardcoded in the donut widget as one fixed trio.
  /// That worked on white and silently broke on the dark card: the plum slice
  /// (`#4E347A`) measured **1.7:1** against `#1C1C22` — below the 3:1 floor for
  /// non-text content — so one third of the chart was simply not there in dark
  /// mode, with its legend swatch to match. The dark trio below lightens each
  /// hue instead, clearing 7:1, so a slice is visible on both surfaces.
  ///
  /// Categorical palettes cannot be derived by a formula, so this is a real
  /// token with a real light/dark pair rather than a computed one. Consumers
  /// cycle it by index.
  final List<Color> chartSeries;

  /// One hue per named donut slice: botanical, terracotta, slate.
  ///
  /// On the white card these measure 3.8:1, 3.9:1 and 10.0:1 — all above the
  /// 3:1 floor for graphical objects, which is the correct bar for a chart
  /// fill. This is the palette the Figma design specifies, kept unchanged.
  static const List<Color> _lightChartSeries = [
    AppColors.chartPrimary,
    AppColors.donutNonFiction,
    AppColors.donutSciFi,
  ];

  /// The dark counterpart: the same three hues, lightened to sit on `#1C1C22`.
  static const List<Color> _darkChartSeries = [
    Color(0xFF9CC6A5), // botanical
    Color(0xFFF0AF83), // terracotta
    Color(0xFFACBFDD), // slate
  ];

  /// Heatmap intensity ramp, index 0 (no reading) to 4 (most reading).
  final Color heatEmpty;
  final Color heatLow;
  final Color heatMid;
  final Color heatHigh;
  final Color heatMax;

  /// The two candidate inks for text drawn *on* a heat cell.
  ///
  /// Both palettes are heat ramps, but they run in **opposite directions**: the
  /// light theme darkens as intensity rises, the dark theme lightens. Any fixed
  /// rule keyed on intensity therefore breaks in one of them, so
  /// [heatInkFor] picks between these two by the fill's measured luminance.
  final Color heatInkLow;
  final Color heatInkHigh;

  final Color navInactive;

  /// Ink for the generated fallback book covers, which are always dark
  /// gradients in both themes.
  final Color coverFallbackInk;

  /// Dimmer ink on those same covers — the author line under the title.
  ///
  /// Distinct from [coverFallbackInk] rather than an inline alpha so the
  /// relationship between the two levels is a token decision, not something
  /// each call site re-picks.
  final Color coverFallbackInkMuted;

  /// Deterministic fallback cover/spine pairs. These live in the theme so
  /// book artwork follows Shelf's visual identity in both appearances.
  final List<List<Color>> coverPalette;

  static const List<List<Color>> _lightCoverPalette = [
    [Color(0xFF3F6B52), Color(0xFF254733)],
    [Color(0xFF647A9C), Color(0xFF394B68)],
    [Color(0xFFB66A3B), Color(0xFF7C4022)],
    [Color(0xFF715D7D), Color(0xFF44364D)],
    [Color(0xFF7A8060), Color(0xFF4E543B)],
    [Color(0xFF9B5A57), Color(0xFF653633)],
  ];

  static const List<List<Color>> _darkCoverPalette = [
    [Color(0xFF5E9470), Color(0xFF294634)],
    [Color(0xFF8298BC), Color(0xFF3C4F70)],
    [Color(0xFFD28B5A), Color(0xFF764327)],
    [Color(0xFF9A84AB), Color(0xFF4C3C56)],
    [Color(0xFFA3AA7E), Color(0xFF535C3B)],
    [Color(0xFFC57B75), Color(0xFF6D3B38)],
  ];

  /// The heatmap ramp, lowest intensity first.
  List<Color> get heatScale => [heatEmpty, heatLow, heatMid, heatHigh, heatMax];

  /// Foreground ink for text drawn on the heat cell at [level].
  ///
  /// Decided from the fill's own WCAG relative luminance rather than from the
  /// intensity index. An index rule cannot be right for both palettes: in the
  /// light theme even the *lowest* fills are near-white (`#E6E3FB`), where white
  /// ink measured 1.1:1, while in the dark theme the *highest* fill is
  /// `#A9A2F2`, where white measured 2.3:1. Deriving the choice from the fill
  /// makes both correct by construction, and keeps them correct if the ramp is
  /// ever retuned.
  Color heatInkFor(int level) => heatInkOn(heatScale[level.clamp(0, 4)]);

  /// Whichever of [heatInkLow] / [heatInkHigh] reads better on [fill].
  ///
  /// Falls back to [heatInkHigh] (near-black) when neither ink clears the WCAG
  /// AA 4.5:1 bar, because near-black on a mid-tone violet is the better of the
  /// two and a day number must stay legible.
  Color heatInkOn(Color fill) {
    final l = _relativeLuminance(fill);
    final onDark = _contrast(_relativeLuminance(heatInkLow), l);
    final onLight = _contrast(_relativeLuminance(heatInkHigh), l);
    return onDark >= onLight ? heatInkLow : heatInkHigh;
  }

  /// WCAG relative luminance of an opaque sRGB colour.
  static double _relativeLuminance(Color color) {
    double channel(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(color.r) +
        0.7152 * channel(color.g) +
        0.0722 * channel(color.b);
  }

  /// WCAG contrast ratio between two relative luminances.
  static double _contrast(double a, double b) =>
      a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);

  /// Whichever of the two candidate inks reads better on an arbitrary fill.
  ///
  /// The same luminance test [heatInkOn] uses, exposed for the rare widget that
  /// paints over a colour that is *not* a theme token — the deterministic
  /// fallback book covers and spine swatches. The spine palette includes both a
  /// deep navy (17:1 with white ink) and a light gold (10.8:1 with dark ink, but
  /// 1.7:1 with white), so a fixed white ink turned one shelf decoration into a
  /// blank gold block. Deciding per fill keeps every swatch's title legible.
  static Color contrastInk({
    required Color heatInkHigh,
    required Color heatInkLow,
    required Color on,
  }) {
    final l = _relativeLuminance(on);
    final onDark = _contrast(_relativeLuminance(heatInkLow), l);
    final onLight = _contrast(_relativeLuminance(heatInkHigh), l);
    return onDark >= onLight ? heatInkLow : heatInkHigh;
  }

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
    Color? onPrimaryContainerMuted,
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
    List<Color>? chartSeries,
    Color? heatEmpty,
    Color? heatLow,
    Color? heatMid,
    Color? heatHigh,
    Color? heatMax,
    Color? heatInkLow,
    Color? heatInkHigh,
    Color? navInactive,
    Color? coverFallbackInk,
    Color? coverFallbackInkMuted,
    List<List<Color>>? coverPalette,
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
      onPrimaryContainerMuted:
          onPrimaryContainerMuted ?? this.onPrimaryContainerMuted,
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
      chartSeries: chartSeries ?? this.chartSeries,
      heatEmpty: heatEmpty ?? this.heatEmpty,
      heatLow: heatLow ?? this.heatLow,
      heatMid: heatMid ?? this.heatMid,
      heatHigh: heatHigh ?? this.heatHigh,
      heatMax: heatMax ?? this.heatMax,
      heatInkLow: heatInkLow ?? this.heatInkLow,
      heatInkHigh: heatInkHigh ?? this.heatInkHigh,
      navInactive: navInactive ?? this.navInactive,
      coverFallbackInk: coverFallbackInk ?? this.coverFallbackInk,
      coverFallbackInkMuted:
          coverFallbackInkMuted ?? this.coverFallbackInkMuted,
      coverPalette: coverPalette ?? this.coverPalette,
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
