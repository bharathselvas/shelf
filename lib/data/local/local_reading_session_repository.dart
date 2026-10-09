import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/reading_activity.dart';
import '../../../domain/models/reading_session.dart';
import '../../../domain/repositories/reading_session_repository.dart';

/// SQLite-backed [ReadingSessionRepository] over `reading_sessions`.
///
/// Rows are domain objects in and out; raw SQLite rows never escape this
/// file. History queries are SQL queries (no full-table load into memory),
/// and every read is ordered newest-first with a deterministic tiebreak
/// (`rowid`, since `started_at` has second-ish granularity).
///
/// The aggregates ([dailyActivity], [bookActivity]) are `GROUP BY` queries so
/// the heatmap and calendar cost one grouped scan per range instead of pulling
/// a year of sessions into Dart to sum there.
class LocalReadingSessionRepository implements ReadingSessionRepository {
  LocalReadingSessionRepository(this._db);

  final Database _db;

  static const _table = 'reading_sessions';

  @override
  Future<void> addSession(ReadingSession session) async {
    _db.execute(
      'INSERT INTO $_table (id, book_id, started_at, ended_at, start_page, end_page) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      _values(session),
    );
  }

  @override
  Future<bool> updateSession(ReadingSession session) async {
    // `pages_read` and duration are derived, never stored, so an update only
    // rewrites the recorded page range and instants; the derived statistics
    // follow automatically and cannot go stale.
    _db.execute(
      'UPDATE $_table SET started_at = ?, ended_at = ?, start_page = ?, end_page = ? '
      'WHERE id = ?',
      [
        session.startedAt.toUtc().toIso8601String(),
        session.endedAt.toUtc().toIso8601String(),
        session.startPage,
        session.endPage,
        session.id,
      ],
    );
    // `updatedRows` is SQLite's `changes()`: how many rows the statement
    // touched. 0 therefore means there was no session with that id.
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> deleteSession(String id) async {
    _db.execute('DELETE FROM $_table WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<ReadingSession?> getSession(String id) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE id = ? LIMIT 1',
      [id],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<ReadingSession>> sessionsForBook(String bookId) async {
    final rows = _db.select(
      'SELECT * FROM $_table WHERE book_id = ? ORDER BY started_at DESC, rowid DESC',
      [bookId],
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<ReadingSession>> recentSessions({int limit = 50}) async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY started_at DESC, rowid DESC LIMIT ?',
      [limit],
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<ReadingSession>> sessionsInRange(DateTime from, DateTime to) async {
    final rows = _db.select(
      'SELECT * FROM $_table '
      'WHERE started_at >= ? AND started_at <= ? '
      'ORDER BY started_at DESC, rowid DESC',
      [from.toUtc().toIso8601String(), to.toUtc().toIso8601String()],
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<ReadingSession>> allSessions() async {
    final rows = _db.select(
      'SELECT * FROM $_table ORDER BY started_at ASC, rowid ASC',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<DailyReadingActivity>> dailyActivity({
    required DateTime from,
    required DateTime to,
  }) async {
    // The range is inclusive of the whole final local day, so the upper bound
    // is the *next* local midnight converted to UTC, minus nothing: comparing
    // against the next day's start keeps every second of the last day in.
    final startUtc = from.toUtc();
    final endUtc = localDayFloor(to).add(const Duration(days: 1)).toUtc();

    // `date(col, 'localtime')` converts each stored UTC instant to the
    // reader's own calendar day *before* grouping, which is what makes the
    // buckets local days rather than UTC days. Minutes are summed from the two
    // instants rather than from a stored column, so there is still no
    // duplicated derived state.
    final rows = _db.select(
      '''
      SELECT date(started_at, 'localtime') AS day,
             COUNT(*) AS session_count,
             SUM(MAX(end_page - start_page, 0)) AS pages,
             SUM(strftime('%s', ended_at) - strftime('%s', started_at)) AS seconds,
             MAX(ended_at) AS last_read,
             COUNT(DISTINCT book_id) AS book_count,
             GROUP_CONCAT(DISTINCT book_id) AS book_ids
      FROM $_table
      WHERE started_at >= ? AND started_at < ?
      GROUP BY day
      ORDER BY day ASC
      ''',
      [startUtc.toIso8601String(), endUtc.toIso8601String()],
    );

    return rows.map((row) {
      final day = localDayFloor(DateTime.parse('${row['day']}T00:00:00'));
      final ids = ((row['book_ids'] as String?) ?? '')
          .split(',')
          .where((id) => id.isNotEmpty)
          .toList()
        ..sort();
      return DailyReadingActivity(
        date: day,
        sessionCount: row['session_count'] as int,
        pagesRead: (row['pages'] as int?) ?? 0,
        // Session durations are whole seconds; a sub-second session still
        // counts as reading time rather than rounding away to nothing.
        readingDuration: Duration(seconds: (row['seconds'] as int?) ?? 0),
        bookIds: ids,
        lastReadAt: DateTime.parse(row['last_read'] as String).toUtc(),
      );
    }).toList();
  }

  @override
  Future<List<BookReadingStats>> bookActivity({
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = _db.select(
      '''
      SELECT book_id,
             COUNT(*) AS session_count,
             SUM(MAX(end_page - start_page, 0)) AS pages,
             SUM(strftime('%s', ended_at) - strftime('%s', started_at)) AS seconds,
             MAX(ended_at) AS last_read
      FROM $_table
      WHERE started_at >= ? AND started_at <= ?
      GROUP BY book_id
      ORDER BY pages DESC, book_id ASC
      ''',
      [from.toUtc().toIso8601String(), to.toUtc().toIso8601String()],
    );
    return rows.map((row) {
      return BookReadingStats(
        bookId: row['book_id'] as String,
        sessionCount: row['session_count'] as int,
        pagesRead: (row['pages'] as int?) ?? 0,
        readingDuration: Duration(seconds: (row['seconds'] as int?) ?? 0),
        lastReadAt: DateTime.parse(row['last_read'] as String).toUtc(),
      );
    }).toList();
  }

  List<Object?> _values(ReadingSession session) => [
    session.id,
    session.bookId,
    session.startedAt.toUtc().toIso8601String(),
    session.endedAt.toUtc().toIso8601String(),
    session.startPage,
    session.endPage,
  ];

  ReadingSession _fromRow(Row row) => ReadingSession(
    id: row['id'] as String,
    bookId: row['book_id'] as String,
    startedAt: DateTime.parse(row['started_at'] as String).toUtc(),
    endedAt: DateTime.parse(row['ended_at'] as String).toUtc(),
    startPage: row['start_page'] as int,
    endPage: row['end_page'] as int,
  );
}