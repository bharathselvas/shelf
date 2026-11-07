import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_spacing.dart';
import 'app_fonts.dart';
import 'app_text_styles.dart';
import 'shelf_colors.dart';

class AppTheme {
  AppTheme._();

  // `ThemeData` is immutable, so these are built once. `fontFamily` applies the
  // bundled Inter family to the whole theme's text, so every text style — and
  // every Material component — resolves to Inter without any network fetch.
  //
  // Colour policy: a theme owns *roles*, never raw constants. Screens ask for
  // `context.c.ink` / `context.c.card` (see `ShelfColors`) instead of naming a
  // light-mode palette entry, which is what makes dark mode a data change
  // rather than a second design.
  static final ThemeData light = _build(Brightness.light);

  // Dark variant, so the Settings appearance control has something real to
  // switch to. Same type scale and spacing as [light] — only role values
  // differ, so no screen needed a visual redesign.
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final c = isDark ? ShelfColors.dark : ShelfColors.light;
    final overlay = isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.onAccent,
      primaryContainer: c.accentContainer,
      onPrimaryContainer: c.onAccentContainer,
      secondary: c.chartSecondary,
      onSecondary: c.ink,
      secondaryContainer: c.cardMuted,
      onSecondaryContainer: c.ink,
      error: c.danger,
      onError: c.onPrimary,
      errorContainer: c.dangerBg,
      onErrorContainer: c.danger,
      surface: c.surface,
      onSurface: c.ink,
      surfaceContainerHighest: c.surfaceMuted,
      onSurfaceVariant: c.inkSecondary,
      outline: c.border,
      outlineVariant: c.divider,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppFonts.inter,
      colorScheme: scheme,
      extensions: <ThemeExtension<dynamic>>[c],
      scaffoldBackgroundColor: c.surfaceCanvas,
      textTheme: _textTheme(c),
      appBarTheme: AppBarTheme(
        backgroundColor: c.surfaceCanvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: overlay,
        titleTextStyle: AppTextStyles.headlineMedium.copyWith(color: c.ink),
        iconTheme: IconThemeData(color: c.ink),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.sheet,
        indicatorColor: Colors.transparent,
        elevation: 0,
        height: AppSpacing.bottomNavHeight,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: c.primary, size: 24);
          }
          return IconThemeData(color: c.navInactive, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppTextStyles.labelSmall.copyWith(
              color: c.primary,
              fontWeight: FontWeight.w600,
            );
          }
          return AppTextStyles.labelSmall.copyWith(color: c.navInactive);
        }),
      ),
      dividerTheme: DividerThemeData(color: c.divider, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        color: c.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 680),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.xl),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 560),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.brightness == Brightness.dark ? c.cardMuted : c.ink,
        contentTextStyle: AppTextStyles.bodyMedium.copyWith(
          color: isDark ? c.ink : c.onPrimary,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.primary,
        linearTrackColor: c.track,
        circularTrackColor: c.track,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.cardMuted,
        selectedColor: c.primaryContainer,
        side: BorderSide(color: c.border),
        labelStyle: AppTextStyles.labelMedium.copyWith(color: c.ink),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
      ),
      iconTheme: IconThemeData(color: c.ink),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: c.ink),
      ),
      listTileTheme: ListTileThemeData(iconColor: c.inkSecondary),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.primary,
        selectionColor: c.primary.withValues(alpha: 0.25),
        selectionHandleColor: c.primary,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.brightness == Brightness.dark ? c.cardMuted : c.ink,
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
        textStyle: AppTextStyles.caption.copyWith(
          color: isDark ? c.ink : c.onPrimary,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.primary,
          side: BorderSide(color: c.border, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          textStyle: AppTextStyles.titleLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          textStyle: AppTextStyles.titleLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.primary,
          textStyle: AppTextStyles.titleLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.cardMuted,
        hintStyle: AppTextStyles.bodyMedium.copyWith(color: c.inkTertiary),
        labelStyle: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: c.primary, width: 1.5),
        ),
      ),
    );
  }

  /// The Material text theme, derived from the shared [AppTextStyles] scale so
  /// the app's named styles and Material components never drift apart in size
  /// or weight — only their colours resolve per brightness.
  static TextTheme _textTheme(ShelfColors c) => TextTheme(
    displayLarge: AppTextStyles.displayLarge.copyWith(color: c.ink),
    displayMedium: AppTextStyles.displayMedium.copyWith(color: c.ink),
    displaySmall: AppTextStyles.displayMedium.copyWith(color: c.ink),
    headlineLarge: AppTextStyles.headlineLarge.copyWith(color: c.ink),
    headlineMedium: AppTextStyles.headlineMedium.copyWith(color: c.ink),
    headlineSmall: AppTextStyles.headlineSmall.copyWith(color: c.ink),
    titleLarge: AppTextStyles.titleLarge.copyWith(color: c.ink),
    titleMedium: AppTextStyles.titleMedium.copyWith(color: c.ink),
    titleSmall: AppTextStyles.labelLarge.copyWith(color: c.inkSecondary),
    bodyLarge: AppTextStyles.bodyLarge.copyWith(color: c.ink),
    bodyMedium: AppTextStyles.bodyMedium.copyWith(color: c.inkSecondary),
    bodySmall: AppTextStyles.bodySmall.copyWith(color: c.inkSecondary),
    labelLarge: AppTextStyles.labelLarge.copyWith(color: c.ink),
    labelMedium: AppTextStyles.labelMedium.copyWith(color: c.inkSecondary),
    labelSmall: AppTextStyles.labelSmall.copyWith(color: c.inkTertiary),
  );
}
