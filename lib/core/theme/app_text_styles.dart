import 'package:flutter/painting.dart';

import 'app_fonts.dart';

/// Named type styles for the Shelf UI, following the iOS Dynamic Type ramp.
///
/// | Style            | iOS role     | Size / weight |
/// | ---------------- | ------------ | ------------- |
/// | displayLarge     | Large Title  | 34 / bold     |
/// | displayMedium    | Title 1      | 28 / bold     |
/// | headlineLarge    | Title 2      | 22 / bold     |
/// | headlineMedium   | Title 3      | 20 / semibold |
/// | headlineSmall    | Headline     | 17 / semibold |
/// | titleLarge       | Headline     | 17 / semibold |
/// | titleMedium      | Callout      | 16 / medium   |
/// | bodyLarge        | Body         | 17 / regular  |
/// | bodyMedium       | Subheadline  | 15 / regular  |
/// | labelLarge       | Subheadline  | 15 / semibold |
/// | bodySmall        | Footnote     | 13 / regular  |
/// | sectionHeader    | Footnote     | 13 / regular  |
/// | labelMedium      | Caption 1    | 12 / medium   |
/// | labelSmall       | Caption 1    | 12 / medium   |
/// | caption          | Caption 2    | 11 / regular  |
///
/// The face is San Francisco on Apple devices and the bundled Inter elsewhere
/// (see [AppFonts]); tracking is tuned per face so both read like iOS.
///
/// **Typography only — no colours.** Colour is supplied per call site from the
/// active theme (`context.c.ink`, `context.c.inkSecondary`, …), so one
/// definition covers both brightnesses. Colours are left unset so a bare style
/// inherits the enclosing `DefaultTextStyle`.
///
/// Each style is a `static final` value built once: they are read inside
/// grid and list item builders.
class AppTextStyles {
  AppTextStyles._();

  static TextStyle _ios(double size, FontWeight weight, {double? height}) =>
      TextStyle(
        fontFamily: AppFonts.familyFor(size),
        fontSize: size,
        fontWeight: weight,
        letterSpacing: AppFonts.trackingFor(size),
        height: height,
      );

  /// Large Title — the root-screen title.
  static final TextStyle displayLarge = _ios(34, FontWeight.w700, height: 1.21);

  /// Title 1.
  static final TextStyle displayMedium = _ios(
    28,
    FontWeight.w700,
    height: 1.21,
  );

  /// Display title for Book Detail, Profile and screen headers: a bold
  /// Title-1-sized face (SF on iOS), as Apple's own apps title their content.
  static final TextStyle editorialTitle = _ios(
    28,
    FontWeight.w700,
    height: 1.18,
  );

  /// Section heading inside a screen — Title 2, bold.
  static final TextStyle editorialHeading = _ios(
    22,
    FontWeight.w700,
    height: 1.27,
  );

  /// Title 2.
  static final TextStyle headlineLarge = _ios(
    22,
    FontWeight.w700,
    height: 1.27,
  );

  /// Title 3.
  static final TextStyle headlineMedium = _ios(
    20,
    FontWeight.w600,
    height: 1.25,
  );

  /// Headline.
  static final TextStyle headlineSmall = _ios(
    17,
    FontWeight.w600,
    height: 1.29,
  );

  /// Headline — also the label weight of buttons.
  static final TextStyle titleLarge = _ios(17, FontWeight.w600, height: 1.29);

  /// Callout.
  static final TextStyle titleMedium = _ios(16, FontWeight.w500, height: 1.31);

  /// Body.
  static final TextStyle bodyLarge = _ios(17, FontWeight.w400, height: 1.35);

  /// Subheadline.
  static final TextStyle bodyMedium = _ios(15, FontWeight.w400, height: 1.4);

  /// Footnote.
  static final TextStyle bodySmall = _ios(13, FontWeight.w400, height: 1.38);

  /// Subheadline, emphasised.
  static final TextStyle labelLarge = _ios(15, FontWeight.w600, height: 1.33);

  /// Caption 1, emphasised.
  static final TextStyle labelMedium = _ios(12, FontWeight.w500, height: 1.33);

  /// Caption 1, emphasised — small overlines and chips.
  static final TextStyle labelSmall = _ios(12, FontWeight.w500, height: 1.33);

  /// Caption 2.
  static final TextStyle caption = _ios(11, FontWeight.w400, height: 1.18);

  /// Grouped-list section header (Footnote), as in iOS Settings.
  static final TextStyle sectionHeader = _ios(
    13,
    FontWeight.w400,
    height: 1.38,
  );
}
