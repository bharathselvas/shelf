import 'package:sqlite3/sqlite3.dart';

import '../../../domain/repositories/settings_repository.dart';

/// SQLite-backed [SettingsRepository] over the `settings` key/value table.
///
/// Defaults: reading goal 12, appearance 'light' — matching the previous
/// in-memory defaults, now durable.
class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository(this._db);

  final Database _db;

  /// Per-quote authors live in the same key/value table, one row each, so no
  /// schema change is needed: `personalQuoteAuthor:<quote id>`.
  static const String _quoteAuthorPrefix = 'personalQuoteAuthor:';

  @override
  Future<AppSettings> getSettings() async {
    final rows = _db.select('SELECT key, value FROM settings');
    var goal = 12;
    var appearance = 'light';
    var author = '';
    var showMark = true;
    var apiKey = '';
    var dailyGoal = AppSettings.defaultDailyGoalMinutes;
    final perQuote = <String, String>{};
    for (final row in rows) {
      final key = row['key'] as String;
      if (key.startsWith(_quoteAuthorPrefix)) {
        perQuote[key.substring(_quoteAuthorPrefix.length)] =
            row['value'] as String;
        continue;
      }
      switch (key) {
        case 'readingGoal':
          goal = int.tryParse(row['value'] as String) ?? 12;
        case 'appearance':
          appearance = row['value'] as String;
        case 'personalQuoteAuthor':
          author = row['value'] as String;
        case 'quoteCardShowMark':
          showMark = row['value'] != 'false';
        case 'googleBooksApiKey':
          apiKey = row['value'] as String;
        case 'dailyGoalMinutes':
          dailyGoal = int.tryParse(row['value'] as String) ?? dailyGoal;
      }
    }
    return AppSettings(
      readingGoal: goal,
      appearance: appearance,
      personalQuoteAuthor: author,
      quoteCardShowMark: showMark,
      personalQuoteAuthors: perQuote,
      googleBooksApiKey: apiKey,
      dailyGoalMinutes: dailyGoal,
    );
  }

  @override
  Future<void> setReadingGoal(int goal) async {
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      'readingGoal',
      '$goal',
    ]);
  }

  @override
  Future<void> setAppearance(String appearance) async {
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      'appearance',
      appearance,
    ]);
  }

  @override
  Future<void> setPersonalQuoteAuthor(String author) async {
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      'personalQuoteAuthor',
      author,
    ]);
  }

  @override
  Future<void> setQuoteCardShowMark(bool show) async {
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      'quoteCardShowMark',
      '$show',
    ]);
  }

  @override
  Future<void> setPersonalQuoteAuthorFor(String quoteId, String author) async {
    final key = '$_quoteAuthorPrefix$quoteId';
    if (author.isEmpty) {
      _db.execute('DELETE FROM settings WHERE key = ?', [key]);
      return;
    }
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      key,
      author,
    ]);
  }

  @override
  Future<void> setGoogleBooksApiKey(String key) async {
    if (key.isEmpty) {
      _db.execute("DELETE FROM settings WHERE key = 'googleBooksApiKey'");
      return;
    }
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      'googleBooksApiKey',
      key,
    ]);
  }

  @override
  Future<void> setDailyGoalMinutes(int minutes) async {
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [
      'dailyGoalMinutes',
      '$minutes',
    ]);
  }
}
