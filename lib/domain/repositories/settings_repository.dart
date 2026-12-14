/// Persisted user preferences, regardless of where they are stored.
///
/// Kept deliberately small: the product's actual preferences only. The string
/// [appearance] holds a stable identifier (e.g. 'light', 'dark', 'system')
/// mapped by the application layer, so the domain stays Flutter-free.
class AppSettings {
  const AppSettings({
    required this.readingGoal,
    required this.appearance,
    this.personalQuoteAuthor = '',
    this.quoteCardShowMark = true,
    this.personalQuoteAuthors = const {},
    this.googleBooksApiKey = '',
    this.dailyGoalMinutes = defaultDailyGoalMinutes,
  });

  static const int defaultDailyGoalMinutes = 20;

  final int readingGoal;
  final String appearance;

  /// The name put on share cards of the reader's own quotes. Empty means
  /// none chosen yet.
  final String personalQuoteAuthor;

  /// Whether share cards carry the Shelf mark.
  final bool quoteCardShowMark;

  /// A name chosen for one personal quote, by quote id. A quote without one
  /// is signed with [personalQuoteAuthor].
  final Map<String, String> personalQuoteAuthors;

  /// The reader's own Google Books API key. Empty means none. A device
  /// setting, never part of a backup.
  final String googleBooksApiKey;

  /// Minutes of reading the reader aims for each day.
  final int dailyGoalMinutes;
}

abstract class SettingsRepository {
  Future<AppSettings> getSettings();

  Future<void> setReadingGoal(int goal);

  Future<void> setAppearance(String appearance);

  Future<void> setPersonalQuoteAuthor(String author);

  Future<void> setQuoteCardShowMark(bool show);

  /// Sets the author of one personal quote; empty removes it.
  Future<void> setPersonalQuoteAuthorFor(String quoteId, String author);

  /// Stores the reader's Google Books API key; empty removes it.
  Future<void> setGoogleBooksApiKey(String key);

  Future<void> setDailyGoalMinutes(int minutes);
}
