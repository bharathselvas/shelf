import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/repositories/reading_session_repository.dart';

/// In-memory [ReadingSessionRepository] for tests/mock state.
///
/// Mirrors the real backend ordering rule: newest first, [startedAt] DESC
/// with insertion order as the deterministic tiebreak.
class MockReadingSessionRepository implements ReadingSessionRepository {
  MockReadingSessionRepository({List<ReadingSession>? seed})
    : _sessions = List<ReadingSession>.of(seed ?? const []);

  final List<ReadingSession> _sessions;

  /// Newest first, matching the SQLite repository's ordering: `started_at`
  /// descending, then reverse insertion order as the tiebreak. Insertion order
  /// — rather than the id string — is what `rowid DESC` yields on disk, so both
  /// backends agree even when two sessions share a start instant.
  List<ReadingSession> _sortAll() {
    final copy = List<ReadingSession>.of(_sessions);
    copy.sort((a, b) {
      final byTime = b.startedAt.compareTo(a.startedAt);
      if (byTime != 0) return byTime;
      return _sessions.indexOf(b).compareTo(_sessions.indexOf(a));
    });
    return copy;
  }

  @override
  Future<void> addSession(ReadingSession session) async {
    _sessions.add(session);
  }

  @override
  Future<ReadingSession?> getSession(String id) async {
    for (final s in _sessions) {
      if (s.id == id) return s;
    }
    return null;
  }

  @override
  Future<List<ReadingSession>> sessionsForBook(String bookId) async =>
      _sortAll().where((s) => s.bookId == bookId).toList();

  @override
  Future<List<ReadingSession>> recentSessions({int limit = 50}) async =>
      _sortAll().take(limit).toList();

  @override
  Future<List<ReadingSession>> sessionsInRange(DateTime from, DateTime to) async =>
      _sortAll()
          .where(
            (s) =>
                !s.startedAt.isBefore(from) && !s.startedAt.isAfter(to),
          )
          .toList();
}
