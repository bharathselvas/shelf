import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Shelf's vivid blue-purple brand accent. It is paired with pure white reading
  // surfaces and chosen to keep white text comfortably legible on primary.
  static const Color primary = Color(0xFF5B5CE2);
  static const Color primaryDark = Color(0xFFA5B4FC);
  static const Color primaryLight = Color(0xFFE8E8FF);

  // Background colors
  static const Color backgroundLight = Color(0xFFFFFFFF);
  static const Color backgroundCard = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF000000);
  static const Color surfaceRaisedLight = Color(0xFFFFFFFF);
  static const Color bookDetailCanvasLight = Color(0xFFFAF7F1);
  static const Color bookDetailSurfaceLight = Color(0xFFFFFDF9);

  // Surface colors
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF0F0FF);

  // Dark-mode surfaces. `backgroundDark` is the scaffold colour; `surfaceDark`
  // is the card/panel colour, matching the light `surface`/`backgroundCard` pair.
  static const Color surfaceDark = Color(0xFF0D0D12);
  static const Color surfaceRaisedDark = Color(0xFF17171F);
  static const Color surfaceVariantDark = Color(0xFF22222C);
  static const Color bookDetailCanvasDark = Color(0xFF000000);
  static const Color bookDetailSurfaceDark = Color(0xFF141414);

  // Text colors
  static const Color textPrimary = Color(0xFF172033);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textTertiary = Color(0xFF64748B);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnPrimaryDark = Color(0xFF1E1B4B);

  // Dark-mode text
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFFCBD5E1);
  static const Color textTertiaryDark = Color(0xFF94A3B8);

  // Navigation
  static const Color navActive = primary;
  static const Color navInactive = Color(0xFF64748B);
  static const Color navigationGlassLight = Color(0xE6FFFFFF);
  static const Color navigationGlassDark = Color(0xCC0D0D12);
  static const Color navigationIndicatorGlassLight = Color(0xEBE8E8FF);
  static const Color navigationIndicatorGlassDark = Color(0xEB312E81);

  // Progress / Reading
  static const Color progressBar = primary;
  static const Color progressTrack = Color(0xFFE2E8F0);

  // Status tags
  static const Color tagReading = primary;
  static const Color tagFinished = Color(0xFF237A57);
  static const Color tagWantToRead = Color(0xFF8B5A00);

  // Divider / Border
  static const Color divider = Color(0xFFE2E8F0);
  static const Color border = Color(0xFFCBD5E1);

  // Dark-mode dividers / borders
  static const Color dividerDark = Color(0xFF393945);
  static const Color borderDark = Color(0xFF4A4A58);
  static const Color progressTrackDark = Color(0xFF34343D);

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
  static const Color heatEmpty = surfaceVariant;
  static const Color heatLow = Color(0xFFC7D2FE);
  static const Color heatMid = Color(0xFF818CF8);
  static const Color heatHigh = Color(0xFF5B5CE2);
  static const Color heatMax = Color(0xFF3730A3);
  static const Color donutNonFiction = Color(0xFFC2410C);
  static const Color donutSciFi = Color(0xFF334155);
  static const Color deltaGreen = tagFinished;
  static const Color deltaGreenBg = Color(0x1A237A57);

  // Streak / positive
  static const Color streak = tagFinished;
  static const Color streakLight = Color(0xFFE3F4EC);

  // Input / stepper
  static const Color stepperBorder = border;
  static const Color stepperText = textPrimary;

  // Error / destructive. Added with the sign-in screen, which is the first
  // place the app reports a failure to the reader.
  static const Color errorRed = Color(0xFFB3261E);
  static const Color errorRedBg = Color(0xFFFCE8E6);
  static const Color errorRedDark = Color(0xFFFFB4AB);
}
