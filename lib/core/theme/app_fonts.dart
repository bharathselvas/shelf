/// Bundled typography configuration.
///
/// Inter is bundled in the app as a font asset (see `pubspec.yaml`), so no
/// network fetch is required at runtime. The family name below must match the
/// `fonts: - family:` entry declared in `pubspec.yaml`.
///
/// Source: upstream rsms/inter (Inter 4.001).
/// License: SIL Open Font License 1.1 — full text in `assets/fonts/OFL.txt`.
class AppFonts {
  AppFonts._();

  /// Font family name of the bundled Inter typeface.
  static const String inter = 'Inter';
}