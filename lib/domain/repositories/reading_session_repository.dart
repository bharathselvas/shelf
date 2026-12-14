import '../models/reading_activity.dart';
import '../models/reading_session.dart';
import '../models/reading_streak.dart';

/// Contract for completed reading sessions, regardless of where they live.
///
/// Data access only: the repository persists completed sessions and answers
/// history queries. Whether a session is *allowed* (single active session,
/// finish integration, page invariants) is decided by the application layer
/// above it.
///
/// The aggregate queries exist so the app never has to load a whole history
/// table into Dart to draw a heatmap or a calendar: SQLite does the filtering
/// and the summing, and rows come back as domain value objects. No raw row map
/// ever reaches the domain or the UI.
abstract class ReadingSessionRepository {
  /// Persists a completed session.
  ///
  /// Throws when a session with the same id already exists: re-persisting the
  /// same id would be a data bug, not a no-op update.
  Future<void> addSession(ReadingSession session);

  /// Replaces the stored fields of an existing session, keeping its id.
  ///
  /// Returns `false` when no session with that id exists. `pagesRead` and
  /// `duration` are derived from the new values, so an edited session's
  /// statistics change immediately and never lag behind the row.
  Future<bool> updateSession(ReadingSession session);

  /// Deletes one session. Returns `false` when it was not there.
  ///
  /// Deleting is observable everywhere with no cache to invalidate: the read
  /// models below are computed from storage on every query, so history,
  /// analytics, heatmap, streaks and calendar all reflect the removal at once.
  Future<bool> deleteSession(String id);

  /// One session by id, or `null` when unknown.
  Future<ReadingSession?> getSession(String id);

  /// All sessions for [bookId], newest first (startedAt DESC).
  Future<List<ReadingSession>> sessionsForBook(String bookId);

  /// Most recent sessions across the whole library, newest first.
  Future<List<ReadingSession>> recentSessions({int limit = 50});

  /// Sessions started within `[from, to]` inclusive, newest first.
  Future<List<ReadingSession>> sessionsInRange(DateTime from, DateTime to);

  /// Every session ever recorded, oldest first.
  ///
  /// For the queries that genuinely need all of them (streaks across full
  /// history, all-time totals). Prefer the aggregates below where they answer
  /// the question.
  Future<List<ReadingSession>> allSessions();

  /// Per-day reading totals for local calendar days in `[from, to]`.
  ///
  /// Days with no reading are **omitted**, so a caller that needs a dense
  /// calendar (heatmap grid, month grid) fills the gaps itself. [from] and [to]
  /// are *local* midnights; the implementation converts them to the UTC
  /// instants that actually bound the range, so a session at 23:40 local lands
  /// on the right day.
  ///
  /// One grouped scan in SQL, rather than transferring a year of sessions into
  /// Dart to sum them.
  Future<List<DailyReadingActivity>> dailyActivity({
    required DateTime from,
    required DateTime to,
  });

  /// Totals per book for sessions started in `[from, to]` (UTC instants).
  Future<List<BookReadingStats>> bookActivity({
    required DateTime from,
    required DateTime to,
  });

  /// Whole-library totals: sessions, pages, reading time and distinct books.
  ///
  /// A `COUNT`/`SUM` over the table, so the number is the real total at any
  /// history size. Screens that would otherwise count a truncated result list
  /// use this instead, which is what keeps a capped list from being presented
  /// as a total.
  Future<SessionTotals> allTimeTotals();
}

/// Streak derivation, shared by every backend.
///
/// Kept beside the repository contract because a streak is a property of the
/// persisted sessions and nothing else — not a UI concern, and never a stored
/// value.
Future<ReadingStreak> streakOf(
  ReadingSessionRepository repository, {
  required DateTime nowLocal,
}) async {
  final sessions = await repository.allSessions();
  return ReadingStreakCalculator.calculate(
    sessions.map((s) => s.startedAt.toLocal()),
    nowLocal: nowLocal,
  );
}
