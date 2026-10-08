import '../models/reading_session.dart';

/// Contract for completed reading sessions, regardless of where they live.
///
/// Data access only: the repository persists completed sessions and answers
/// history queries. Whether a session is *allowed* (single active session,
/// finish integration, page invariants) is decided by the application layer
/// above it.
abstract class ReadingSessionRepository {
  /// Persists a completed session.
  Future<void> addSession(ReadingSession session);

  /// One session by id, or `null` when unknown.
  Future<ReadingSession?> getSession(String id);

  /// All sessions for [bookId], newest first (startedAt DESC).
  Future<List<ReadingSession>> sessionsForBook(String bookId);

  /// Most recent sessions across the whole library, newest first.
  Future<List<ReadingSession>> recentSessions({int limit = 50});

  /// Sessions started within [from, to] (inclusive), newest first.
  Future<List<ReadingSession>> sessionsInRange(DateTime from, DateTime to);
}
