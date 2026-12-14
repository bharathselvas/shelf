import 'package:flutter/cupertino.dart'
    show
        CupertinoPageTransitionsBuilder,
        CupertinoTextThemeData,
        CupertinoThemeData;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_spacing.dart';
import 'app_colors.dart';
import 'app_fonts.dart';
import 'app_text_styles.dart';
import 'shelf_colors.dart';

class AppTheme {
  AppTheme._();

  // `ThemeData` is immutable, so these are built once. The theme asks for iOS
  // behaviour and look on every platform (see `platform:` below); the font is
  // San Francisco on Apple devices and the bundled Inter elsewhere.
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

    // iOS press feedback is a dim, not an ink ripple.
    final pressed = WidgetStateProperty.resolveWith<Color?>(
      (states) => states.contains(WidgetState.pressed)
          ? c.ink.withValues(alpha: 0.08)
          : Colors.transparent,
    );
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.button)),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // iOS behaviour on every platform: Cupertino page transitions with the
      // edge swipe-back gesture, bouncing overscroll, iOS text selection, and
      // `.adaptive` widgets (dialogs, switches, spinners) rendering as Cupertino.
      platform: TargetPlatform.iOS,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const CupertinoPageTransitionsBuilder(),
        },
      ),
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: c.ink.withValues(alpha: 0.06),
      hoverColor: c.ink.withValues(alpha: 0.04),
      fontFamily: AppFonts.familyFor(17),
      colorScheme: scheme,
      extensions: <ThemeExtension<dynamic>>[c],
      scaffoldBackgroundColor: c.surfaceCanvas,
      canvasColor: c.surfaceCanvas,
      textTheme: _textTheme(c),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: c.primary,
        primaryContrastingColor: c.onPrimary,
        scaffoldBackgroundColor: c.surfaceCanvas,
        barBackgroundColor: c.navigationGlass,
        textTheme: CupertinoTextThemeData(
          primaryColor: c.primary,
          textStyle: AppTextStyles.bodyLarge.copyWith(color: c.ink),
          actionTextStyle: AppTextStyles.bodyLarge.copyWith(color: c.primary),
          navTitleTextStyle: AppTextStyles.headlineSmall.copyWith(color: c.ink),
          navLargeTitleTextStyle: AppTextStyles.displayLarge.copyWith(
            color: c.ink,
          ),
          navActionTextStyle: AppTextStyles.bodyLarge.copyWith(
            color: c.primary,
          ),
          tabLabelTextStyle: AppTextStyles.caption.copyWith(
            color: c.navInactive,
            fontWeight: FontWeight.w500,
          ),
          pickerTextStyle: AppTextStyles.headlineMedium.copyWith(
            color: c.ink,
            fontWeight: FontWeight.w400,
          ),
          dateTimePickerTextStyle: AppTextStyles.headlineMedium.copyWith(
            color: c.ink,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.surfaceCanvas,
        foregroundColor: c.primary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: overlay,
        titleTextStyle: AppTextStyles.headlineSmall.copyWith(color: c.ink),
        iconTheme: IconThemeData(color: c.primary),
        actionsIconTheme: IconThemeData(color: c.primary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.navigationGlass,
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
            return AppTextStyles.caption.copyWith(
              color: c.primary,
              fontWeight: FontWeight.w500,
            );
          }
          return AppTextStyles.caption.copyWith(color: c.navInactive);
        }),
      ),
      // Hairline separators, as in iOS tables.
      dividerTheme: DividerThemeData(
        color: c.divider,
        thickness: AppSpacing.hairline,
        space: AppSpacing.hairline,
      ),
      // Inset-grouped cells: no border, no shadow, continuous corner.
      cardTheme: CardThemeData(
        color: c.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.card)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.sheet,
        modalBackgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: 0.4),
        showDragHandle: true,
        dragHandleColor: c.inkTertiary.withValues(alpha: 0.45),
        dragHandleSize: const Size(36, 5),
        elevation: 0,
        constraints: const BoxConstraints(maxWidth: 680),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.sheet,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        constraints: const BoxConstraints(maxWidth: 560),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.dialog)),
        ),
        titleTextStyle: AppTextStyles.headlineSmall.copyWith(color: c.ink),
        contentTextStyle: AppTextStyles.bodyMedium.copyWith(color: c.ink),
      ),
      // iOS has no snackbar; a floating, rounded HUD over the tab bar is the
      // closest native-feeling transient message.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: isDark
            ? const Color(0xF22C2C2E)
            : const Color(0xF21C1C1E),
        contentTextStyle: AppTextStyles.bodyMedium.copyWith(
          color: Colors.white,
        ),
        actionTextColor: c.brightness == Brightness.dark
            ? c.primary
            : AppColors.primaryDark,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.card)),
        ),
        insetPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.bottomNavHeight + AppSpacing.lg,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.primary,
        linearTrackColor: c.track,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 4,
        borderRadius: const BorderRadius.all(Radius.circular(AppRadii.pill)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.cardMuted,
        selectedColor: c.primary,
        secondarySelectedColor: c.primary,
        checkmarkColor: c.onPrimary,
        showCheckmark: false,
        side: BorderSide.none,
        labelStyle: AppTextStyles.labelLarge.copyWith(color: c.ink),
        secondaryLabelStyle: AppTextStyles.labelLarge.copyWith(
          color: c.onPrimary,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        shape: const StadiumBorder(),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? c.card : c.cardMuted,
          ),
          foregroundColor: WidgetStatePropertyAll(c.ink),
          side: WidgetStatePropertyAll(BorderSide(color: c.cardMuted)),
          overlayColor: pressed,
          textStyle: WidgetStatePropertyAll(AppTextStyles.labelLarge),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadii.sm)),
            ),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF9F9F9),
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        textStyle: AppTextStyles.bodyLarge.copyWith(color: c.ink),
        labelTextStyle: WidgetStatePropertyAll(
          AppTextStyles.bodyLarge.copyWith(color: c.ink),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.menu)),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(
            isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF9F9F9),
          ),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadii.menu)),
            ),
          ),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(3),
        radius: const Radius.circular(AppRadii.pill),
        thumbColor: WidgetStatePropertyAll(
          c.inkTertiary.withValues(alpha: 0.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.primary,
        inactiveTrackColor: c.track,
        thumbColor: Colors.white,
        overlayColor: Colors.transparent,
        trackHeight: 4,
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.success : c.track,
        ),
      ),
      iconTheme: IconThemeData(color: c.ink),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: c.primary,
          minimumSize: const Size(AppSpacing.minTap, AppSpacing.minTap),
        ).copyWith(overlayColor: pressed),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.primary,
        textColor: c.ink,
        titleTextStyle: AppTextStyles.bodyLarge.copyWith(color: c.ink),
        subtitleTextStyle: AppTextStyles.bodySmall.copyWith(
          color: c.inkSecondary,
        ),
        minVerticalPadding: AppSpacing.md - 1,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.primary,
        selectionColor: c.primary.withValues(alpha: 0.25),
        selectionHandleColor: c.primary,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? c.cardMuted : const Color(0xF21C1C1E),
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
        textStyle: AppTextStyles.caption.copyWith(color: Colors.white),
      ),
      // iOS "gray" button: tinted label on a quiet fill, no outline.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.primary,
          backgroundColor: c.cardMuted,
          side: BorderSide.none,
          shape: buttonShape,
          minimumSize: const Size(AppSpacing.minTap, AppSpacing.minTap),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          textStyle: AppTextStyles.titleLarge,
        ).copyWith(overlayColor: pressed),
      ),
      // iOS filled button.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.cardMuted,
          disabledForegroundColor: c.inkTertiary,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: buttonShape,
          minimumSize: const Size(AppSpacing.minTap, AppSpacing.buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          textStyle: AppTextStyles.titleLarge,
        ).copyWith(overlayColor: pressed),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.cardMuted,
          disabledForegroundColor: c.inkTertiary,
          shape: buttonShape,
          minimumSize: const Size(AppSpacing.minTap, AppSpacing.buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          textStyle: AppTextStyles.titleLarge,
        ).copyWith(overlayColor: pressed),
      ),
      // iOS plain button: tint-coloured label, no container.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.primary,
          minimumSize: const Size(AppSpacing.minTap, AppSpacing.minTap),
          textStyle: AppTextStyles.bodyLarge,
        ).copyWith(overlayColor: pressed),
      ),
      // iOS rounded text field: quiet fill, no outline, tint cursor.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.cardMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        hintStyle: AppTextStyles.bodyLarge.copyWith(color: c.inkTertiary),
        labelStyle: AppTextStyles.bodyLarge.copyWith(color: c.inkSecondary),
        floatingLabelStyle: AppTextStyles.bodySmall.copyWith(
          color: c.inkSecondary,
        ),
        prefixIconColor: c.inkTertiary,
        suffixIconColor: c.inkTertiary,
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.field)),
          borderSide: BorderSide.none,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.field)),
          borderSide: BorderSide.none,
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.field)),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadii.field)),
          borderSide: BorderSide(color: c.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(AppRadii.field)),
          borderSide: BorderSide(color: c.danger, width: 1),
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
