class AppSpacing {
  AppSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double xxxl = 32.0;
  static const double xxxxl = 48.0;

  // Screen horizontal padding — the iOS layout margin.
  static const double screenPadding = 16.0;

  // Card
  static const double cardPadding = 16.0;
  static const double cardRadius = AppRadii.card;

  /// The iOS tab bar's content height (excluding the home-indicator inset).
  static const double bottomNavHeight = 50.0;

  /// Apple's minimum hit target.
  static const double minTap = 44.0;

  /// Height of a full-width filled button.
  static const double buttonHeight = 50.0;

  /// A single-pixel iOS separator on a 2× screen.
  static const double hairline = 0.5;
}

class AppRadii {
  AppRadii._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 10.0;
  static const double lg = 14.0;
  static const double xl = 16.0;
  static const double xxl = 20.0;
  static const double pill = 100.0;

  // iOS component radii.
  /// Book covers: a crisp, small corner, as in a real book's printed edge.
  static const double cover = 5.0;
  static const double card = 12.0;
  static const double field = 10.0;
  static const double button = 12.0;
  static const double menu = 13.0;
  static const double dialog = 14.0;
  static const double sheet = 12.0;
}
