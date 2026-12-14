import '../models/reading_goal.dart';

/// Persisted reading goals, regardless of storage.
///
/// One goal per (type, period): [upsertGoal] replaces the goal occupying a slot
/// rather than adding a second one, so a reader cannot end up with two
/// competing "books per year" targets.
abstract class ReadingGoalRepository {
  /// Every goal, newest period first, ties broken by type name so the order is
  /// deterministic.
  Future<List<ReadingGoal>> getGoals();

  /// Inserts or replaces [goal] by its [ReadingGoal.slotKey].
  ///
  /// Returns the stored goal: the same [ReadingGoal], or an existing one whose
  /// id is reused when the slot was already occupied.
  Future<ReadingGoal> upsertGoal(ReadingGoal goal);

  /// Deletes one goal. Returns `false` when it was not there.
  Future<bool> deleteGoal(String id);

  /// The goal in [slot]'s slot — type and period — or `null`.
  Future<ReadingGoal?> goalForType(
    ReadingGoalType type, {
    required int year,
    int? month,
  });
}
