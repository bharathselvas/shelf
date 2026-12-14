import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Typography families and tracking.
///
/// Shelf uses the iOS type system everywhere. On an iPhone or iPad the text is
/// set in the system San Francisco face, through the engine's
/// `CupertinoSystemText` / `CupertinoSystemDisplay` aliases (the same ones
/// Flutter's own Cupertino widgets use). San Francisco cannot be bundled for
/// other platforms, so everywhere else the bundled Inter is used instead:
/// it was designed for the same job and sits closest to SF in proportion.
///
/// Inter is bundled as a font asset (see `pubspec.yaml`), so no network fetch
/// is required. Source: upstream rsms/inter (Inter 4.001). License: SIL Open
/// Font License 1.1 — full text in `assets/fonts/OFL.txt`.
class AppFonts {
  AppFonts._();

  /// Font family name of the bundled Inter typeface.
  static const String inter = 'Inter';

  /// True when running on an Apple mobile device, where SF is available.
  ///
  /// Deliberately the *host* platform, not `ThemeData.platform`: the theme
  /// asks for iOS behaviour on every platform, but only an Apple device
  /// actually has the San Francisco font installed.
  static bool get useSystemSF =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// The text family for a style of [size] logical pixels.
  ///
  /// SF switches from its Text to its Display optical size at 20pt, exactly as
  /// UIKit does.
  static String familyFor(double size) {
    if (!useSystemSF) return inter;
    return size >= 20 ? 'CupertinoSystemDisplay' : 'CupertinoSystemText';
  }

  /// Letter spacing, in logical pixels, for [size].
  ///
  /// SF values are Apple's published tracking table. Inter uses its designer's
  /// dynamic-metrics curve (`-0.0223 + 0.185·e^(-0.1745·size)` em), which
  /// tightens large titles and opens up captions the way SF does.
  static double trackingFor(double size) {
    if (useSystemSF) {
      return switch (size.round()) {
        34 => 0.40,
        28 => 0.38,
        22 => -0.26,
        20 => -0.45,
        17 => -0.43,
        16 => -0.31,
        15 => -0.23,
        13 => -0.08,
        11 => 0.06,
        _ => 0,
      };
    }
    final em = -0.0223 + 0.185 * math.exp(-0.1745 * size);
    return em * size;
  }
}
