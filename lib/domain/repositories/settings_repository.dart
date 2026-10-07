/// Persisted user preferences, regardless of where they are stored.
///
/// Kept deliberately small: the product's actual preferences only. The string
/// [appearance] holds a stable identifier (e.g. 'light', 'dark', 'dynamic')
/// mapped by the application layer, so the domain stays Flutter-free.
class AppSettings {
  const AppSettings({required this.readingGoal, required this.appearance});

  final int readingGoal;
  final String appearance;
}

abstract class SettingsRepository {
  Future<AppSettings> getSettings();

  Future<void> setReadingGoal(int goal);

  Future<void> setAppearance(String appearance);
}
