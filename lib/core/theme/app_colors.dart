import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Primary purple accent used for buttons, active states, progress bars
  static const Color primary = Color(0xFF6C63FF);
  static const Color primaryLight = Color(0xFFEEEDFF);

  // Background colors
  static const Color backgroundLight = Color(0xFFFAFAFA);
  static const Color backgroundCard = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF121212);

  // Surface colors
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF5F5F5);

  // Dark-mode surfaces. `backgroundDark` is the scaffold colour; `surfaceDark`
  // is the card/panel colour, matching the light `surface`/`backgroundCard` pair.
  static const Color surfaceDark = Color(0xFF1C1C22);
  static const Color surfaceVariantDark = Color(0xFF2A2A33);

  // Text colors
  static const Color textPrimary = Color(0xFF1A1A2E);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textTertiary = Color(0xFF9CA3AF);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // Dark-mode text
  static const Color textPrimaryDark = Color(0xFFF2F2F7);
  static const Color textSecondaryDark = Color(0xFFA1A1AE);
  static const Color textTertiaryDark = Color(0xFF71717E);

  // Navigation
  static const Color navActive = Color(0xFF6C63FF);
  static const Color navInactive = Color(0xFFBBBBBB);

  // Progress / Reading
  static const Color progressBar = Color(0xFF6C63FF);
  static const Color progressTrack = Color(0xFFE5E7EB);

  // Status tags
  static const Color tagReading = Color(0xFF6C63FF);
  static const Color tagFinished = Color(0xFF10B981);
  static const Color tagWantToRead = Color(0xFFF59E0B);

  // Divider / Border
  static const Color divider = Color(0xFFE5E7EB);
  static const Color border = Color(0xFFE5E7EB);

  // Dark-mode dividers / borders
  static const Color dividerDark = Color(0xFF33333D);
  static const Color borderDark = Color(0xFF33333D);
  static const Color progressTrackDark = Color(0xFF33333D);

  // Analytics chart colors
  static const Color chartPrimary = Color(0xFF6C63FF);
  static const Color chartSecondary = Color(0xFFBBB8FF);
  static const Color activityActive = Color(0xFF6C63FF);
  static const Color activityLight = Color(0xFFD4D2FF);
  static const Color activityMedium = Color(0xFF9C98FF);

  // Donut chart genre colors
  static const Color genreFic = Color(0xFF6C63FF);
  static const Color genreNon = Color(0xFFFF8C42);
  static const Color genreSci = Color(0xFF4ADE80);

  // Analytics screen — exact Figma tokens (iOS-style neutrals + violet line).
  // Kept separate from the app-wide palette so the rest of the UI is untouched.
  static const Color analyticsInk = Color(0xFF1C1C1E);
  static const Color analyticsSecondary = Color(0xFF636366);
  static const Color analyticsTertiary = Color(0xFFAEAEB2);
  static const Color analyticsSegment = Color(0xFFF2F2F7);
  static const Color analyticsCard = Color(0xFFFAFAFA);
  static const Color analyticsLine = Color(0xFF7F77DD);
  static const Color heatEmpty = Color(0xFFF2F2F7);
  static const Color heatLow = Color(0xFFE6E3FB);
  static const Color heatMid = Color(0xFFC8C2F6);
  static const Color heatHigh = Color(0xFF9F95ED);
  static const Color heatMax = Color(0xFF7F77DD);
  static const Color donutNonFiction = Color(0xFFD85A30);
  static const Color donutSciFi = Color(0xFF4E347A);
  static const Color deltaGreen = Color(0xFF34C759);
  static const Color deltaGreenBg = Color(0x1A34C759);

  // Streak / positive
  static const Color streak = Color(0xFF10B981);
  static const Color streakLight = Color(0xFFD1FAE5);

  // Input / stepper
  static const Color stepperBorder = Color(0xFFE5E7EB);
  static const Color stepperText = Color(0xFF1A1A2E);

  // Error / destructive. Added with the sign-in screen, which is the first
  // place the app reports a failure to the reader.
  static const Color errorRed = Color(0xFFD32F2F);
  static const Color errorRedBg = Color(0xFFFDECEA);
  static const Color errorRedDark = Color(0xFFFF8A80);
}
