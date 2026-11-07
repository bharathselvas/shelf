import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Shelf's botanical accent. This is deliberately low-chroma: reading
  // content owns the screen, while actions, progress and selection use green
  // as a calm, consistent signal.
  static const Color primary = Color(0xFF3F6B52);
  static const Color primaryDark = Color(0xFF9CC6A5);
  static const Color primaryLight = Color(0xFFDDEBDC);

  // Background colors
  static const Color backgroundLight = Color(0xFFF7F5F0);
  static const Color backgroundCard = Color(0xFFFFFEFA);
  static const Color backgroundDark = Color(0xFF171B17);
  static const Color surfaceRaisedLight = Color(0xFFFFFFFF);

  // Surface colors
  static const Color surface = Color(0xFFFFFEFA);
  static const Color surfaceVariant = Color(0xFFF0EEE7);

  // Dark-mode surfaces. `backgroundDark` is the scaffold colour; `surfaceDark`
  // is the card/panel colour, matching the light `surface`/`backgroundCard` pair.
  static const Color surfaceDark = Color(0xFF1E241E);
  static const Color surfaceRaisedDark = Color(0xFF252C25);
  static const Color surfaceVariantDark = Color(0xFF2C342C);

  // Text colors
  static const Color textPrimary = Color(0xFF21261F);
  static const Color textSecondary = Color(0xFF586156);
  static const Color textTertiary = Color(0xFF747C72);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnPrimaryDark = Color(0xFF152118);

  // Dark-mode text
  static const Color textPrimaryDark = Color(0xFFE7EAE3);
  static const Color textSecondaryDark = Color(0xFFC0C7BD);
  static const Color textTertiaryDark = Color(0xFF929A91);

  // Navigation
  static const Color navActive = primary;
  static const Color navInactive = Color(0xFF747C72);

  // Progress / Reading
  static const Color progressBar = primary;
  static const Color progressTrack = Color(0xFFE6E4DC);

  // Status tags
  static const Color tagReading = primary;
  static const Color tagFinished = Color(0xFF3E7654);
  static const Color tagWantToRead = Color(0xFF8A5A16);

  // Divider / Border
  static const Color divider = Color(0xFFE6E4DC);
  static const Color border = Color(0xFFD8D7CE);

  // Dark-mode dividers / borders
  static const Color dividerDark = Color(0xFF313A31);
  static const Color borderDark = Color(0xFF3A433A);
  static const Color progressTrackDark = Color(0xFF3A433A);

  // Analytics chart colors
  static const Color chartPrimary = primary;
  static const Color chartSecondary = Color(0xFF8CB59A);
  static const Color activityActive = primary;
  static const Color activityLight = Color(0xFFCFE1D1);
  static const Color activityMedium = Color(0xFF76A486);

  // Donut chart genre colors
  static const Color genreFic = primary;
  static const Color genreNon = Color(0xFFB66A3B);
  static const Color genreSci = Color(0xFF647A9C);

  // Analytics palette: botanical primary with muted earth and slate series.
  static const Color analyticsInk = textPrimary;
  static const Color analyticsSecondary = textSecondary;
  static const Color analyticsTertiary = textTertiary;
  static const Color analyticsSegment = surfaceVariant;
  static const Color analyticsCard = backgroundCard;
  static const Color analyticsLine = primary;
  static const Color heatEmpty = surfaceVariant;
  static const Color heatLow = Color(0xFFE2EEE2);
  static const Color heatMid = Color(0xFFB9D4BC);
  static const Color heatHigh = Color(0xFF76A486);
  static const Color heatMax = primary;
  static const Color donutNonFiction = Color(0xFFB66A3B);
  static const Color donutSciFi = Color(0xFF647A9C);
  static const Color deltaGreen = tagFinished;
  static const Color deltaGreenBg = Color(0x1A3E7654);

  // Streak / positive
  static const Color streak = tagFinished;
  static const Color streakLight = Color(0xFFE1F1E4);

  // Input / stepper
  static const Color stepperBorder = border;
  static const Color stepperText = textPrimary;

  // Error / destructive. Added with the sign-in screen, which is the first
  // place the app reports a failure to the reader.
  static const Color errorRed = Color(0xFFB3261E);
  static const Color errorRedBg = Color(0xFFFCE8E6);
  static const Color errorRedDark = Color(0xFFFFB4AB);
}
