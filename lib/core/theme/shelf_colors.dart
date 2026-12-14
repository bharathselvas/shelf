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
    required this.bookDetailCanvas,
    required this.bookDetailSurface,
    required this.profileCanvas,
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
    required this.navigationGlass,
    required this.navigationIndicatorGlass,
    required this.coverFallbackInk,
    required this.coverFallbackInkMuted,
    required this.coverPalette,
  });

  /// iOS light palette: grouped grey canvas, white cells, blue-purple tint.
  static const ShelfColors light = ShelfColors(
    brightness: Brightness.light,
    bookDetailCanvas: AppColors.bookDetailCanvasLight,
    bookDetailSurface: AppColors.bookDetailSurfaceLight,
    profileCanvas: AppColors.backgroundLight,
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
    onPrimaryContainer: Color(0xFF312E81),
    onPrimaryContainerMuted: Color(0xFF433E83),
    readingTag: AppColors.tagReading,
    readingTagBg: Color(0x1F5B5CE2),
    finishedTag: AppColors.tagFinished,
    finishedTagBg: Color(0x1F1F7A35),
    wantTag: AppColors.tagWantToRead,
    wantTagBg: Color(0x1FC93400),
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
    navigationGlass: AppColors.navigationGlassLight,
    navigationIndicatorGlass: AppColors.navigationIndicatorGlassLight,
    coverFallbackInk: Colors.white,
    coverFallbackInkMuted: Color(0xB3FFFFFF),
    coverPalette: _lightCoverPalette,
  );

  /// iOS dark palette: true-black canvas, elevated grey cells, lighter tint.
  static const ShelfColors dark = ShelfColors(
    brightness: Brightness.dark,
    bookDetailCanvas: AppColors.bookDetailCanvasDark,
    bookDetailSurface: AppColors.bookDetailSurfaceDark,
    profileCanvas: AppColors.bookDetailCanvasDark,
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
    primaryContainer: Color(0xFF312E81),
    onPrimaryContainer: Color(0xFFEEF2FF),
    onPrimaryContainerMuted: Color(0xFFC7D2FE),
    readingTag: Color(0xFFA5B4FC),
    readingTagBg: Color(0x2EA5B4FC),
    finishedTag: Color(0xFF30D158),
    finishedTagBg: Color(0x3330D158),
    wantTag: Color(0xFFFF9F0A),
    wantTagBg: Color(0x33FF9F0A),
    danger: AppColors.errorRedDark,
    dangerBg: Color(0x33FF453A),
    success: Color(0xFF30D158),
    successBg: Color(0x3330D158),
    chartLine: Color(0xFFA5B4FC),
    chartSecondary: Color(0xFFC7D2FE),
    chartSeries: _darkChartSeries,
    // In dark mode the scale has to run light-ward as intensity rises, or the
    // busiest days would read as the emptiest cells.
    heatEmpty: AppColors.surfaceVariantDark,
    heatLow: Color(0xFF312E81),
    heatMid: Color(0xFF4F46E5),
    heatHigh: Color(0xFFA5B4FC),
    heatMax: Color(0xFFC7D2FE),
    heatInkLow: Colors.white,
    heatInkHigh: Color(0xFF000000),
    navInactive: AppColors.textTertiaryDark,
    navigationGlass: AppColors.navigationGlassDark,
    navigationIndicatorGlass: AppColors.navigationIndicatorGlassDark,
    coverFallbackInk: Colors.white,
    coverFallbackInkMuted: Color(0xB3FFFFFF),
    coverPalette: _darkCoverPalette,
  );

  final Brightness brightness;
  final Color bookDetailCanvas;
  final Color bookDetailSurface;
  final Color profileCanvas;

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
  /// This token provides supporting copy that stays readable on the pale blue
  /// container without borrowing the page-level `inkSecondary`.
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
  /// Categorical colours are explicitly paired for white and dark blue-purple
  /// surfaces so every slice stays distinguishable in either appearance.
  ///
  /// Categorical palettes cannot be derived by a formula, so this is a real
  /// token with a real light/dark pair rather than a computed one. Consumers
  /// cycle it by index.
  final List<Color> chartSeries;

  /// One hue per named donut slice: blue, terracotta, slate.
  ///
  /// Each hue contrasts with the white card above the 3:1 floor for graphical
  /// objects. Keep the trio distinct so adjacent chart categories stay clear.
  static const List<Color> _lightChartSeries = [
    AppColors.chartPrimary,
    AppColors.donutNonFiction,
    AppColors.donutSciFi,
  ];

  /// The dark counterpart uses lighter hues for the deep blue-purple surface.
  static const List<Color> _darkChartSeries = [
    Color(0xFFA5B4FC), // blue-purple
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

  /// Translucent navigation pane and selected-tab glass treatments.
  final Color navigationGlass;
  final Color navigationIndicatorGlass;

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
    [Color(0xFF5B5CE2), Color(0xFF312E81)],
    [Color(0xFF647A9C), Color(0xFF394B68)],
    [Color(0xFFB66A3B), Color(0xFF7C4022)],
    [Color(0xFF715D7D), Color(0xFF44364D)],
    [Color(0xFF7A8060), Color(0xFF4E543B)],
    [Color(0xFF9B5A57), Color(0xFF653633)],
  ];

  static const List<List<Color>> _darkCoverPalette = [
    [Color(0xFF818CF8), Color(0xFF312E81)],
    [Color(0xFF8298BC), Color(0xFF3C4F70)],
    [Color(0xFFD28B5A), Color(0xFF764327)],
    [Color(0xFF9A84AB), Color(0xFF4C3C56)],
    [Color(0xFFA3AA7E), Color(0xFF535C3B)],
    [Color(0xFFC57B75), Color(0xFF6D3B38)],
  ];

  /// The fallback-cover gradient for the book with [id]. Deterministic across
  /// runs (`String.hashCode` is not), so a book keeps its colours.
  List<Color> coverColorsFor(String id) {
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return coverPalette[hash % coverPalette.length];
  }

  /// The shade over a blurred cover (see `ArtworkBackdrop`), top to bottom,
  /// with its stops. Deepens toward the foot, where actions sit.
  List<Color> get artworkScrim => const [
    AppColors.artworkScrimTop,
    AppColors.artworkScrimMid,
    AppColors.artworkScrimBottom,
  ];
  static const List<double> artworkScrimStops = [0, 0.55, 1];

  /// Named four-colour meshes a quote card can be drawn on, besides the
  /// book's own cover. Theme-independent: a card is always dark-shaded.
  List<(String, List<Color>)> get quoteMeshes => const [
    ('Dusk', AppColors.meshDusk),
    ('Ember', AppColors.meshEmber),
    ('Sunset', AppColors.meshSunset),
    ('Ocean', AppColors.meshOcean),
    ('Aurora', AppColors.meshAurora),
    ('Grape', AppColors.meshGrape),
    ('Gold', AppColors.meshGold),
    ('Crimson', AppColors.meshCrimson),
    ('Flare', AppColors.meshFlare),
    ('Inferno', AppColors.meshInferno),
    ('Neon', AppColors.meshNeon),
    ('Cobalt', AppColors.meshCobalt),
    ('Lagoon', AppColors.meshLagoon),
    ('Peach', AppColors.meshPeach),
    ('Forest', AppColors.meshForest),
    ('Midnight', AppColors.meshMidnight),
    ('Rose gold', AppColors.meshRoseGold),
    ('Lavender', AppColors.meshLavender),
    ('Coral reef', AppColors.meshCoral),
    ('Mono', AppColors.meshMono),
  ];

  /// Drawn under an artwork backdrop until its blur has been made.
  Color get artworkFallback => AppColors.artworkFallback;

  /// Text and icons on an artwork backdrop: white in both themes, because the
  /// backdrop is always shaded dark.
  Color get onArtwork => coverFallbackInk;

  /// Supporting text on an artwork backdrop.
  Color get onArtworkSecondary => AppColors.artworkInkSecondary;

  /// A frosted panel or quiet button laid on an artwork backdrop.
  Color get artworkPanel => AppColors.artworkPanel;
  Color get artworkPanelShade => AppColors.artworkPanelShade;

  /// The heatmap ramp, lowest intensity first.
  List<Color> get heatScale => [heatEmpty, heatLow, heatMid, heatHigh, heatMax];

  /// Foreground ink for text drawn on the heat cell at [level].
  ///
  /// Selected from the fill's own WCAG relative luminance rather than from the
  /// intensity index. The light ramp darkens and the dark ramp lightens, so
  /// deriving foreground ink from each fill keeps day labels legible if either
  /// palette is retuned.
  Color heatInkFor(int level) => heatInkOn(heatScale[level.clamp(0, 4)]);

  /// Whichever of [heatInkLow] / [heatInkHigh] reads better on [fill].
  ///
  /// Falls back to [heatInkHigh] (near-black) when neither ink clears the WCAG
  /// AA 4.5:1 bar, because near-black on a mid-tone blue is the better of the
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
    Color? bookDetailCanvas,
    Color? bookDetailSurface,
    Color? profileCanvas,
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
    Color? navigationGlass,
    Color? navigationIndicatorGlass,
    Color? coverFallbackInk,
    Color? coverFallbackInkMuted,
    List<List<Color>>? coverPalette,
  }) {
    return ShelfColors(
      brightness: brightness ?? this.brightness,
      bookDetailCanvas: bookDetailCanvas ?? this.bookDetailCanvas,
      bookDetailSurface: bookDetailSurface ?? this.bookDetailSurface,
      profileCanvas: profileCanvas ?? this.profileCanvas,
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
      navigationGlass: navigationGlass ?? this.navigationGlass,
      navigationIndicatorGlass:
          navigationIndicatorGlass ?? this.navigationIndicatorGlass,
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
