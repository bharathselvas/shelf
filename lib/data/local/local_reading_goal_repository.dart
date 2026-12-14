import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/reading_goal.dart';
import '../../../domain/repositories/reading_goal_repository.dart';

/// SQLite-backed [ReadingGoalRepository] over `reading_goals`.
///
/// The one-goal-per-slot rule is enforced by the table's unique index, and
/// [upsertGoal] resolves the conflict by looking up the occupying row and
/// keeping its id — so an "edit" is an update of the same row rather than a
/// delete plus insert, and no progress data elsewhere ever points at a
/// vanishing goal.
class LocalReadingGoalRepository implements ReadingGoalRepository {
  LocalReadingGoalRepository(this._db);

  final Database _db;

  static const _table = 'reading_goals';

  @override
  Future<List<ReadingGoal>> getGoals() async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY period_year DESC, '
      'CASE WHEN period_month IS NULL THEN 0 ELSE 1 END DESC, '
      'period_month DESC, type ASC',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<ReadingGoal> upsertGoal(ReadingGoal goal) async {
    final existing = await _occupant(goal);
    final stored = existing == null
        ? goal
        : ReadingGoal(
            id: existing.id,
            type: goal.type,
            target: goal.target,
            year: goal.year,
            month: goal.month,
          );
    _db.execute(
      'INSERT OR REPLACE INTO $_table '
      '(id, type, target, period_year, period_month, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        stored.id,
        stored.type.storageKey,
        stored.target,
        stored.year,
        stored.month,
        DateTime.now().toUtc().toIso8601String(),
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
    return stored;
  }

  /// The goal already occupying [goal]'s (type, year, month) slot, if any.
  ///
  /// Month is compared with `IS`, which matches NULL against NULL — the yearly
  /// case, where `period_month IS NULL` is the identity.
  Future<ReadingGoal?> _occupant(ReadingGoal goal) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE type = ? AND period_year = ? '
      'AND period_month IS ? LIMIT 1',
      [goal.type.storageKey, goal.year, goal.month],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<bool> deleteGoal(String id) async {
    _db.execute('DELETE FROM $_table WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<ReadingGoal?> goalForType(
    ReadingGoalType type, {
    required int year,
    int? month,
  }) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE type = ? AND period_year = ? '
      'AND period_month IS ? LIMIT 1',
      [type.storageKey, year, month],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  ReadingGoal _fromRow(Row row) => ReadingGoal(
    id: row['id'] as String,
    // An unknown persisted type must not crash the reader's goal list; the
    // CHECK constraint already prevents one being written, so this is only
    // reachable from a hand-edited database.
    type:
        ReadingGoalType.fromStorageKey(row['type'] as String) ??
        ReadingGoalType.booksPerYear,
    target: row['target'] as int,
    year: row['period_year'] as int,
    month: row['period_month'] as int?,
  );
}
