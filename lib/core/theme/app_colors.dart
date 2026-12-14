import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Shelf's blue-purple brand accent, used as the iOS tint colour. Surfaces,
  // labels and separators below follow the iOS system palette (grouped
  // background, secondary grouped background, label/secondaryLabel, separator),
  // with label greys darkened just enough to keep WCAG AA for body copy.
  static const Color primary = Color(0xFF5B5CE2);
  static const Color primaryDark = Color(0xFFA5B4FC);
  static const Color primaryLight = Color(0xFFE8E8FF);

  // Background colors
  static const Color backgroundLight = Color(0xFFF2F2F7);
  static const Color backgroundCard = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF000000);
  static const Color surfaceRaisedLight = Color(0xFFFFFFFF);
  static const Color bookDetailCanvasLight = Color(0xFFFFFFFF);
  static const Color bookDetailSurfaceLight = Color(0xFFF2F2F7);

  // Surface colors
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEFEFF4);

  // Dark-mode surfaces. `backgroundDark` is the scaffold colour; `surfaceDark`
  // is the card/panel colour, matching the light `surface`/`backgroundCard` pair.
  static const Color surfaceDark = Color(0xFF1C1C1E);
  static const Color surfaceRaisedDark = Color(0xFF1C1C1E);
  static const Color surfaceVariantDark = Color(0xFF2C2C2E);
  static const Color bookDetailCanvasDark = Color(0xFF000000);
  static const Color bookDetailSurfaceDark = Color(0xFF1C1C1E);

  // Text colors
  static const Color textPrimary = Color(0xFF000000);
  static const Color textSecondary = Color(0xFF545458);
  static const Color textTertiary = Color(0xFF6E6E73);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnPrimaryDark = Color(0xFF1E1B4B);

  // Dark-mode text
  static const Color textPrimaryDark = Color(0xFFFFFFFF);
  static const Color textSecondaryDark = Color(0xFFAEAEB2);
  static const Color textTertiaryDark = Color(0xFF8E8E93);

  // Navigation
  static const Color navActive = primary;
  static const Color navInactive = Color(0xFF7C7C80);
  static const Color navigationGlassLight = Color(0xF0F2F2F7);
  static const Color navigationGlassDark = Color(0xF0000000);
  static const Color navigationIndicatorGlassLight = Color(0x00000000);
  static const Color navigationIndicatorGlassDark = Color(0x00000000);

  // Progress / Reading
  static const Color progressBar = primary;
  static const Color progressTrack = Color(0xFFE5E5EA);

  // Status tags
  static const Color tagReading = primary;
  static const Color tagFinished = Color(0xFF1F7A35);
  static const Color tagWantToRead = Color(0xFFC93400);

  // Divider / Border
  static const Color divider = Color(0xFFE5E5EA);
  static const Color border = Color(0xFFC6C6C8);

  // Dark-mode dividers / borders
  static const Color dividerDark = Color(0xFF38383A);
  static const Color borderDark = Color(0xFF48484A);
  static const Color progressTrackDark = Color(0xFF3A3A3C);

  // Analytics chart colors
  static const Color chartPrimary = primary;
  static const Color chartSecondary = Color(0xFF818CF8);
  static const Color activityActive = primary;
  static const Color activityLight = Color(0xFFC7D2FE);
  static const Color activityMedium = Color(0xFF818CF8);

  // Donut chart genre colors
  static const Color genreFic = primary;
  static const Color genreNon = Color(0xFFC2410C);
  static const Color genreSci = Color(0xFF334155);

  // Analytics palette: blue-purple brand accent with terracotta and slate series.
  static const Color analyticsInk = textPrimary;
  static const Color analyticsSecondary = textSecondary;
  static const Color analyticsTertiary = textTertiary;
  static const Color analyticsSegment = surfaceVariant;
  static const Color analyticsCard = backgroundCard;
  static const Color analyticsLine = primary;
  static const Color heatEmpty = Color(0xFFEBEBF0);
  static const Color heatLow = Color(0xFFC7D2FE);
  static const Color heatMid = Color(0xFF818CF8);
  static const Color heatHigh = Color(0xFF5B5CE2);
  static const Color heatMax = Color(0xFF3730A3);
  static const Color donutNonFiction = Color(0xFFC2410C);
  static const Color donutSciFi = Color(0xFF334155);
  static const Color deltaGreen = tagFinished;
  static const Color deltaGreenBg = Color(0x1F1F7A35);

  // Streak / positive
  static const Color streak = tagFinished;
  static const Color streakLight = Color(0xFFE3F5E7);

  // Input / stepper
  static const Color stepperBorder = border;
  static const Color stepperText = textPrimary;

  // Artwork backdrop: the shade laid over a blurred cover so white type stays
  // readable on any sleeve. Theme-independent, like the fallback-cover ink.
  static const Color artworkScrimTop = Color(0x57000000);
  static const Color artworkScrimMid = Color(0x7A000000);
  static const Color artworkScrimBottom = Color(0xA3000000);
  static const Color artworkFallback = Color(0xFF121212);
  static const Color artworkPanel = Color(0x1FFFFFFF);
  static const Color artworkPanelShade = Color(0x12000000);
  static const Color artworkInkSecondary = Color(0x99FFFFFF);

  // Quote-card mesh backgrounds: four colours each, drawn as soft blobs
  // (after the BitChord player's welcome meshes).
  static const List<Color> meshEmber = [
    Color(0xFFFA2D48),
    Color(0xFF7B2FF7),
    Color(0xFFFF7A45),
    Color(0xFF2E1A8A),
  ];
  static const List<Color> meshSunset = [
    Color(0xFFFF4E8A),
    Color(0xFFFF9A3C),
    Color(0xFFE0245E),
    Color(0xFF6A1B9A),
  ];
  static const List<Color> meshOcean = [
    Color(0xFF1E88E5),
    Color(0xFF00BFA5),
    Color(0xFF5E35B1),
    Color(0xFF0D47A1),
  ];
  static const List<Color> meshAurora = [
    Color(0xFF00C853),
    Color(0xFF00B8D4),
    Color(0xFF7C4DFF),
    Color(0xFF1A237E),
  ];
  static const List<Color> meshGrape = [
    Color(0xFFD500F9),
    Color(0xFFFF4081),
    Color(0xFF651FFF),
    Color(0xFF4A148C),
  ];
  static const List<Color> meshGold = [
    Color(0xFFFFB300),
    Color(0xFFFF5252),
    Color(0xFFF06292),
    Color(0xFF6D2E46),
  ];
  static const List<Color> meshDusk = [
    Color(0xFF3A1C71),
    Color(0xFFD76D77),
    Color(0xFF2B5876),
    Color(0xFFFFAF7B),
  ];

  static const List<Color> meshCrimson = [
    Color(0xFFFF1E3C),
    Color(0xFFC2185B),
    Color(0xFFFF8F3D),
    Color(0xFF4A1C8C),
  ];
  static const List<Color> meshFlare = [
    Color(0xFFE53935),
    Color(0xFFFF6E40),
    Color(0xFFAD1457),
    Color(0xFF311B92),
  ];
  static const List<Color> meshInferno = [
    Color(0xFFFF3D00),
    Color(0xFFD81B60),
    Color(0xFF8E24AA),
    Color(0xFFB71C1C),
  ];
  static const List<Color> meshNeon = [
    Color(0xFFF50057),
    Color(0xFFFF9100),
    Color(0xFFC51162),
    Color(0xFF4527A0),
  ];
  static const List<Color> meshCobalt = [
    Color(0xFF1E3C72),
    Color(0xFF2A5298),
    Color(0xFF3B6FD8),
    Color(0xFF14254D),
  ];
  static const List<Color> meshLagoon = [
    Color(0xFF00C9A7),
    Color(0xFF0081CF),
    Color(0xFF845EC2),
    Color(0xFF003F5C),
  ];
  static const List<Color> meshPeach = [
    Color(0xFFFF9A8B),
    Color(0xFFFF6A88),
    Color(0xFFFFC3A0),
    Color(0xFF8E44AD),
  ];
  static const List<Color> meshForest = [
    Color(0xFF11998E),
    Color(0xFF38EF7D),
    Color(0xFF0B486B),
    Color(0xFF1D4350),
  ];
  static const List<Color> meshMidnight = [
    Color(0xFF0F2027),
    Color(0xFF2C5364),
    Color(0xFF4B79A1),
    Color(0xFF203A43),
  ];
  static const List<Color> meshRoseGold = [
    Color(0xFFB76E79),
    Color(0xFFF6D365),
    Color(0xFFE8A0BF),
    Color(0xFF5D3A4A),
  ];
  static const List<Color> meshLavender = [
    Color(0xFFA18CD1),
    Color(0xFFFBC2EB),
    Color(0xFF8EC5FC),
    Color(0xFF6A5ACD),
  ];
  static const List<Color> meshCoral = [
    Color(0xFFFF7E5F),
    Color(0xFFFEB47B),
    Color(0xFFFF5E62),
    Color(0xFF2B5876),
  ];
  static const List<Color> meshMono = [
    Color(0xFF5A5A5A),
    Color(0xFF1C1C1C),
    Color(0xFF8A8A8A),
    Color(0xFF000000),
  ];

  // Error / destructive. Added with the sign-in screen, which is the first
  // place the app reports a failure to the reader.
  static const Color errorRed = Color(0xFFD70015);
  static const Color errorRedBg = Color(0xFFFFE5E7);
  static const Color errorRedDark = Color(0xFFFF453A);
}
