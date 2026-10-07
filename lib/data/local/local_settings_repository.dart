import 'package:sqlite3/sqlite3.dart';

import '../../../domain/repositories/settings_repository.dart';

/// SQLite-backed [SettingsRepository] over the `settings` key/value table.
///
/// Defaults: reading goal 12, appearance 'light' — matching the previous
/// in-memory defaults, now durable.
class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository(this._db);

  final Database _db;

  @override
  Future<AppSettings> getSettings() async {
    final rows = _db.select('SELECT key, value FROM settings');
    var goal = 12;
    var appearance = 'light';
    for (final row in rows) {
      switch (row['key'] as String) {
        case 'readingGoal':
          goal = int.tryParse(row['value'] as String) ?? 12;
        case 'appearance':
          appearance = row['value'] as String;
      }
    }
    return AppSettings(readingGoal: goal, appearance: appearance);
  }

  @override
  Future<void> setReadingGoal(int goal) async {
    _db.execute(
      'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
      ['readingGoal', '$goal'],
    );
  }

  @override
  Future<void> setAppearance(String appearance) async {
    _db.execute(
      'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
      ['appearance', appearance],
    );
  }
}
