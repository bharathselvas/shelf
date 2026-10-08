import 'package:sqlite3/sqlite3.dart';

import '../../../domain/models/reading_session.dart';
import '../../../domain/repositories/reading_session_repository.dart';

/// SQLite-backed [ReadingSessionRepository] over `reading_sessions`.
///
/// Rows are domain objects in and out; raw SQLite rows never escape this
/// file. History queries are SQL queries (no full-table load into memory),
/// and every read is ordered newest-first with a deterministic tiebreak
/// (`rowid`, since `started_at` has second-ish granularity).
class LocalReadingSessionRepository implements ReadingSessionRepository {
  LocalReadingSessionRepository(this._db);

  final Database _db;

  static const _table = 'reading_sessions';

  @override
  Future<void> addSession(ReadingSession session) async {
    _db.execute(
      'INSERT INTO $_table (id, book_id, started_at, ended_at, start_page, end_page) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [
        session.id,
        session.bookId,
        session.startedAt.toUtc().toIso8601String(),
        session.endedAt.toUtc().toIso8601String(),
        session.startPage,
        session.endPage,
      ],
    );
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

  ReadingSession _fromRow(Row row) => ReadingSession(
    id: row['id'] as String,
    bookId: row['book_id'] as String,
    startedAt: DateTime.parse(row['started_at'] as String).toUtc(),
    endedAt: DateTime.parse(row['ended_at'] as String).toUtc(),
    startPage: row['start_page'] as int,
    endPage: row['end_page'] as int,
  );
}
