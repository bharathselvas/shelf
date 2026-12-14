import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/repositories/reading_session_repository.dart';

/// In-memory [ReadingSessionRepository] for tests/mock state.
///
/// Mirrors the real backend exactly where behaviour is observable: ordering,
/// duplicate-id rejection, missing-row results, and the aggregates derived from
/// the same sessions. The local-day grouping uses Dart's `toLocal()`, which is
/// the same calendar day SQLite's `date(col,'localtime')` produces for the same
/// instants, so tests built on the mock see the same numbers as production.
class MockReadingSessionRepository implements ReadingSessionRepository {
  MockReadingSessionRepository({
    List<ReadingSession>? seed,
    this.allSessionsError,
  }) : _sessions = List<ReadingSession>.of(seed ?? const []);

  final List<ReadingSession> _sessions;
  Object? allSessionsError;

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
    if (_sessions.any((s) => s.id == session.id)) {
      throw StateError('Duplicate reading session id: ${session.id}');
    }
    _sessions.add(session);
  }

  @override
  Future<bool> updateSession(ReadingSession session) async {
    final index = _sessions.indexWhere((s) => s.id == session.id);
    if (index == -1) return false;
    _sessions[index] = session;
    return true;
  }

  @override
  Future<bool> deleteSession(String id) async {
    final before = _sessions.length;
    _sessions.removeWhere((s) => s.id == id);
    return _sessions.length != before;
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
  Future<List<ReadingSession>> sessionsInRange(
    DateTime from,
    DateTime to,
  ) async => _sortAll()
      .where((s) => !s.startedAt.isBefore(from) && !s.startedAt.isAfter(to))
      .toList();

  @override
  Future<List<ReadingSession>> allSessions() async {
    // ignore: only_throw_errors
    if (allSessionsError case final error?) throw error;
    final copy = List<ReadingSession>.of(_sessions);
    copy.sort((a, b) {
      final byTime = a.startedAt.compareTo(b.startedAt);
      if (byTime != 0) return byTime;
      return _sessions.indexOf(a).compareTo(_sessions.indexOf(b));
    });
    return copy;
  }

  @override
  Future<List<DailyReadingActivity>> dailyActivity({
    required DateTime from,
    required DateTime to,
  }) async {
    final startUtc = from.toUtc();
    final endUtc = localDayFloor(to).add(const Duration(days: 1)).toUtc();

    final byDay = <String, List<ReadingSession>>{};
    for (final session in _sessions) {
      if (session.startedAt.isBefore(startUtc)) continue;
      if (!session.startedAt.isBefore(endUtc)) continue;
      byDay
          .putIfAbsent(
            localDayKey(localDayOfInstant(session.startedAt)),
            () => [],
          )
          .add(session);
    }

    final days = byDay.keys.toList()..sort();
    return days.map((key) {
      final group = byDay[key]!;
      final ids = group.map((s) => s.bookId).toSet().toList()..sort();
      var pages = 0;
      var seconds = 0;
      DateTime? last;
      for (final session in group) {
        pages += session.pagesRead;
        seconds += session.duration.inSeconds;
        if (last == null || session.endedAt.isAfter(last)) {
          last = session.endedAt;
        }
      }
      final date = DateTime.parse(key);
      return DailyReadingActivity(
        date: DateTime(date.year, date.month, date.day),
        sessionCount: group.length,
        pagesRead: pages,
        readingDuration: Duration(seconds: seconds),
        bookIds: ids,
        lastReadAt: last,
      );
    }).toList();
  }

  @override
  Future<List<BookReadingStats>> bookActivity({
    required DateTime from,
    required DateTime to,
  }) async {
    final inRange = _sessions
        .where((s) => !s.startedAt.isBefore(from) && !s.startedAt.isAfter(to))
        .toList();
    final byBook = <String, List<ReadingSession>>{};
    for (final session in inRange) {
      byBook.putIfAbsent(session.bookId, () => []).add(session);
    }
    final stats = byBook.entries.map((entry) {
      var pages = 0;
      var seconds = 0;
      DateTime? last;
      for (final session in entry.value) {
        pages += session.pagesRead;
        seconds += session.duration.inSeconds;
        if (last == null || session.endedAt.isAfter(last)) {
          last = session.endedAt;
        }
      }
      return BookReadingStats(
        bookId: entry.key,
        sessionCount: entry.value.length,
        pagesRead: pages,
        readingDuration: Duration(seconds: seconds),
        lastReadAt: last,
      );
    }).toList();
    stats.sort((a, b) {
      final byPages = b.pagesRead.compareTo(a.pagesRead);
      return byPages != 0 ? byPages : a.bookId.compareTo(b.bookId);
    });
    return stats;
  }

  @override
  Future<SessionTotals> allTimeTotals() async {
    var pages = 0;
    var seconds = 0;
    final books = <String>{};
    for (final session in _sessions) {
      pages += session.pagesRead;
      seconds += session.duration.inSeconds;
      books.add(session.bookId);
    }
    return SessionTotals(
      sessionCount: _sessions.length,
      pagesRead: pages,
      readingDuration: Duration(seconds: seconds),
      booksRead: books.length,
    );
  }
}
