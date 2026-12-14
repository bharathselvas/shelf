import '../../domain/models/reading_goal.dart';
import '../../domain/models/reading_session.dart';
import 'shelf_coordinator_host.dart';
import 'shelf_validation.dart';

/// Goals and goal progress, extracted from [ShelfState].
///
/// Pure persistence + derived progress over real session data. Period
/// attribution is by each goal's own stored window, never by "now", so a
/// passed month reports against itself (see [goalProgress]).
class GoalCoordinator {
  GoalCoordinator(ShelfStateHost host) : _host = host;

  final ShelfStateHost _host;

  /// Every stored goal, newest period first.
  Future<List<ReadingGoal>> goals() async {
    final repo = _host.goalRepository;
    if (repo == null) return const [];
    try {
      return await repo.getGoals();
    } catch (e) {
      _host.fail(e);
      Error.throwWithStackTrace(e, StackTrace.current);
    }
  }

  /// Creates or replaces a goal.
  ///
  /// One goal per (type, period): setting "50 books in 2026" twice edits the
  /// same goal rather than creating a competing target. Values below 1 are
  /// rejected before storage, and an invalid [ReadingGoal] cannot be built in
  /// the first place.
  Future<bool> saveGoal({
    required ReadingGoalType type,
    required int target,
    int? year,
    int? month,
  }) async {
    final repo = _host.goalRepository;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    if (target < 1) {
      _host.reject(ShelfValidationError.invalidGoalTarget);
      return false;
    }
    final now = _host.nowUtc().toLocal();
    final goal = ReadingGoal(
      id: _host.ids.next('goal'),
      type: type,
      target: target,
      year: year ?? now.year,
      month: type.isMonthly ? (month ?? now.month) : null,
    );
    try {
      await repo.upsertGoal(goal);
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Deletes a goal by id.
  Future<bool> deleteGoal(String id) async {
    final repo = _host.goalRepository;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      if (!await repo.deleteGoal(id)) {
        _host.reject(ShelfValidationError.goalNotFound);
        return false;
      }
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Real progress for every stored goal.
  ///
  /// Books come from finished shelf entries; pages come from recorded
  /// sessions. Nothing is incremented by hand, so progress cannot drift.
  ///
  /// Progress is measured against each goal's **own stored period**, not
  /// against "now" — see the class doc.
  Future<List<GoalProgress>> goalProgress({
    required List<ReadingSession> sessions,
    required Set<String> finishedBookIds,
  }) async {
    final goals = await this.goals();
    if (goals.isEmpty) return const [];

    return goals
        .map(
          (goal) => GoalProgress(
            goal: goal,
            current: goal.type.countsBooks
                ? finishedReadWithin(
                    sessions,
                    finishedBookIds,
                    goal.periodStart,
                    goal.periodEnd,
                  )
                : pagesReadWithin(sessions, goal.periodStart, goal.periodEnd),
          ),
        )
        .toList();
  }

  /// Finished books with at least one session inside `[from, to)`.
  ///
  /// The shelf records current status, not a finish date, so a book can only
  /// be attributed to a period when its reading activity falls inside it. That
  /// is the strongest claim the stored data supports, and it is never
  /// inflated: a finished book with no sessions counts for no period rather
  /// than for all.
  static int finishedReadWithin(
    List<ReadingSession> sessions,
    Set<String> finishedIds,
    DateTime from,
    DateTime to,
  ) {
    if (finishedIds.isEmpty) return 0;
    final counted = <String>{};
    for (final session in sessions) {
      if (!finishedIds.contains(session.bookId)) continue;
      final local = session.startedAt.toLocal();
      if (local.isBefore(from) || !local.isBefore(to)) continue;
      counted.add(session.bookId);
    }
    return counted.length;
  }

  /// Pages read across sessions started inside `[from, to)`.
  static int pagesReadWithin(
    List<ReadingSession> sessions,
    DateTime from,
    DateTime to,
  ) => sessions
      .where((session) {
        final local = session.startedAt.toLocal();
        return !local.isBefore(from) && local.isBefore(to);
      })
      .fold(0, (sum, session) => sum + session.pagesRead);
}
