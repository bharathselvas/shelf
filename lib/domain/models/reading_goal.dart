/// Personal reading goals.
///
/// Three goal kinds, one shape: a [ReadingGoalType], a target, and the period it
/// covers. Progress is **derived** from the shelf and from real reading
/// sessions — there is no stored counter to drift out of step with them.
///
/// Invariants, enforced in the constructor:
/// * `target` must be positive (a goal of zero books is not a goal).
/// * `year` must be a plausible calendar year.
/// * [ReadingGoalType.booksPerMonth] and [ReadingGoalType.pagesPerMonth] require
///   a `month` in `1..12`; [ReadingGoalType.booksPerYear] must have none.
library;

enum ReadingGoalType {
  booksPerYear('Books per year'),
  booksPerMonth('Books per month'),
  pagesPerMonth('Pages per month');

  const ReadingGoalType(this.label);

  final String label;

  /// Whether progress is measured in finished books (true) or pages read.
  bool get countsBooks =>
      this == ReadingGoalType.booksPerYear ||
      this == ReadingGoalType.booksPerMonth;

  /// Whether the goal is scoped to a single month rather than a year.
  bool get isMonthly =>
      this == ReadingGoalType.booksPerMonth ||
      this == ReadingGoalType.pagesPerMonth;

  /// The stable identifier used in the database and the export format.
  String get storageKey => name;

  /// Resolves a persisted identifier, or `null` when unknown.
  static ReadingGoalType? fromStorageKey(String value) {
    for (final type in ReadingGoalType.values) {
      if (type.storageKey == value) return type;
    }
    return null;
  }
}

/// One reading goal.
class ReadingGoal {
  final String id;
  final ReadingGoalType type;

  /// What to achieve: books, or pages. Always > 0.
  final int target;

  /// Calendar year the goal belongs to.
  final int year;

  /// Calendar month `1..12` for monthly goals, `null` for yearly ones.
  final int? month;

  ReadingGoal({
    required this.id,
    required this.type,
    required this.target,
    required this.year,
    this.month,
  }) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Goal id must be non-empty.');
    }
    if (target < 1) {
      throw ArgumentError.value(target, 'target', 'Goal target must be >= 1.');
    }
    if (year < 1970 || year > 9999) {
      throw ArgumentError.value(year, 'year', 'Invalid goal year.');
    }
    if (type.isMonthly) {
      if (month == null || month! < 1 || month! > 12) {
        throw ArgumentError.value(
          month,
          'month',
          'Monthly goals need a month in 1..12.',
        );
      }
    } else if (month != null) {
      throw ArgumentError.value(
        month,
        'month',
        'Yearly goals must not have a month.',
      );
    }
  }

  /// First day of the period this goal covers, local midnight.
  DateTime get periodStart =>
      type.isMonthly ? DateTime(year, month!) : DateTime(year);

  /// First day *after* the period, local midnight. Exclusive bound.
  DateTime get periodEnd =>
      type.isMonthly ? DateTime(year, month! + 1) : DateTime(year + 1);

  /// Whether [at] falls inside this goal's period.
  bool covers(DateTime at) =>
      !at.isBefore(periodStart) && at.isBefore(periodEnd);

  /// Whether this is the goal a reader would mean for "now" on [at]: same type,
  /// and the period containing that instant.
  bool appliesAt(DateTime at) => type.isMonthly ? covers(at) : at.year == year;

  /// `2026` for a yearly goal, `2026-10` for a monthly one.
  String get periodLabel =>
      type.isMonthly ? '$year-${month!.toString().padLeft(2, '0')}' : '$year';

  ReadingGoal copyWith({int? target}) => ReadingGoal(
    id: id,
    type: type,
    target: target ?? this.target,
    year: year,
    month: month,
  );

  /// The identity of a goal's *slot*: one goal per (type, period). Editing an
  /// existing goal replaces it rather than stacking duplicates.
  String get slotKey => '${type.storageKey}@$periodLabel';

  @override
  bool operator ==(Object other) =>
      other is ReadingGoal &&
      other.id == id &&
      other.type == type &&
      other.target == target &&
      other.year == year &&
      other.month == month;

  @override
  int get hashCode => Object.hash(id, type, target, year, month);

  @override
  String toString() =>
      'ReadingGoal($slotKey -> $target ${type.countsBooks ? 'books' : 'pages'})';
}

/// A goal with its real progress filled in.
///
/// [current] is measured from the shelf (finished books) or from sessions
/// (pages) — never from a stored tally. [achieved] therefore cannot disagree
/// with the underlying data.
class GoalProgress {
  final ReadingGoal goal;

  /// Books finished, or pages read, inside the goal's period.
  final int current;

  const GoalProgress({required this.goal, required this.current});

  static GoalProgress of(ReadingGoal goal) =>
      GoalProgress(goal: goal, current: 0);

  int get target => goal.target;

  /// `0.0..1.0`. Clamped, so over-achievement reads as complete rather than
  /// overflowing a progress bar.
  double get fraction =>
      target <= 0 ? 0 : (current / target).clamp(0.0, 1.0).toDouble();

  int get percent => (fraction * 100).round();

  bool get achieved => current >= target;

  int get remaining => target - current;

  /// `23 / 50`
  String get label => '$current / $target';

  String get unit => goal.type.countsBooks ? 'books' : 'pages';
}
