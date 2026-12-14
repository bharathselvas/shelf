import '../../domain/models/reading_session.dart';

/// Generates readable, collision-free ids for the entities a reader creates
/// (notes, bookmarks, quotes, goals, manually added sessions).
///
/// The scheme is `${kind}_${microsecondsSinceEpoch}_${sequence}`:
/// * the timestamp keeps ids readable and roughly sortable in a database dump;
/// * the sequence disambiguates two ids minted inside the same microsecond —
///   which a plain timestamp cannot guarantee under a fixed injected clock in
///   tests, where "now" legitimately does not advance between calls.
///
/// Ids are opaque to the domain; only uniqueness matters.
class ShelfIdGenerator {
  ShelfIdGenerator({DateTime Function()? nowFn})
    : _nowFn = nowFn ?? DateTime.now;

  final DateTime Function() _nowFn;

  int _sequence = 0;

  String next(String kind) {
    final stamp = _nowFn().toUtc().microsecondsSinceEpoch;
    final seq = _sequence++;
    return '${kind}_${stamp}_$seq';
  }

  /// A session id derived from the session itself rather than the clock.
  ///
  /// Includes the start and end instants so re-running the same actions
  /// reproduces the same id, matching how the live reader path names the
  /// sessions it ends. Deliberately does *not* consult [next], so a
  /// hand-entered session keeps a stable, content-derived identity.
  String sessionId(ReadingSession session) {
    final seq = _sequence++;
    return '${session.bookId}::session::'
        '${session.startedAt.toUtc().microsecondsSinceEpoch}::'
        '${session.endedAt.toUtc().microsecondsSinceEpoch}::$seq';
  }
}
