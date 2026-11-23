import 'package:flutter/material.dart';

import 'app_fonts.dart';

/// Named type styles for the Shelf UI.
///
/// **Typography only — no colours.** These used to bake
/// `AppColors.textPrimary` in, which meant every screen rendered dark ink on
/// a dark scaffold once dark theme was switched on. Colour is now supplied per
/// call site from the active theme (`context.c.ink`, `context.c.inkSecondary`,
/// `context.c.inkTertiary`), so one definition covers both brightnesses.
///
/// Inter is bundled as an app asset (see `assets/fonts/`), so these styles
/// resolve without any network access. Each style is a `static final`
/// value: `TextStyle` is immutable, so building each one once avoids
/// re-allocating it on every access (these are read inside
/// `GridView`/`ListView` `itemBuilder`s).
///
/// Colours are unset rather than transparent, so a bare `AppTextStyles.x`
/// inherits the enclosing `DefaultTextStyle` / `TextTheme` colour instead of
/// forcing a light-mode value.
class AppTextStyles {
  AppTextStyles._();

  static final TextStyle displayLarge = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.7,
    height: 1.18,
  );

  /// Serif display for the Book Detail and Profile editorial hierarchy.
  static final TextStyle editorialTitle = TextStyle(
    fontFamily: 'serif',
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.16,
  );

  static final TextStyle editorialHeading = TextStyle(
    fontFamily: 'serif',
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  static final TextStyle displayMedium = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    height: 1.23,
  );

  static final TextStyle headlineLarge = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.27,
  );

  static final TextStyle headlineMedium = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 20,
    fontWeight: FontWeight.w600,
  );

  static final TextStyle headlineSmall = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  static final TextStyle titleLarge = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  static final TextStyle titleMedium = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 15,
    fontWeight: FontWeight.w500,
  );

  static final TextStyle bodyLarge = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.55,
  );

  static final TextStyle bodyMedium = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static final TextStyle bodySmall = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 13,
    fontWeight: FontWeight.w400,
  );

  static final TextStyle labelLarge = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static final TextStyle labelMedium = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );

  static final TextStyle labelSmall = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
  );

  static final TextStyle caption = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 11,
    fontWeight: FontWeight.w400,
  );

  static final TextStyle sectionHeader = TextStyle(
    fontFamily: AppFonts.inter,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
  );
}
