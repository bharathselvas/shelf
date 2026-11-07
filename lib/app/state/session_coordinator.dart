import '../../domain/models/reading_activity.dart';
import '../../domain/models/reading_session.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/repositories/reading_session_repository.dart';
import 'active_reading_session.dart';
import 'book_content.dart';
import 'shelf_coordinator_host.dart';
import 'shelf_validation.dart';

/// Reading sessions, extracted from [ShelfState]:
/// the live in-progress marker, the historical CRUD and the history queries.
///
/// The open-session marker is held here (in memory, never persisted — a
/// session is written exactly once, when it ends) and every write goes through
/// this class so "persist exactly one session" stays true for every way a
/// session can end.
///
/// Shelf membership and the book's current page are the shelf cache's truth,
/// so this class asks the host for them rather than keeping a copy.
class SessionCoordinator {
  SessionCoordinator(ShelfStateHost host) : _host = host;

  final ShelfStateHost _host;

  /// The one reading session currently open, or `null` when idle.
  ///
  /// In-memory only, by design: a session is persisted exactly once, when it
  /// ends. Keeping the open marker in memory means a force-kill can never
  /// leave behind a phantom "active" session pointing at stale state, and a
  /// half-finished session is never counted as history.
  ActiveReadingSession? _activeSession;
  ActiveReadingSession? get activeSession => _activeSession;

  /// Whether the book with [bookId] has the open session.
  bool isSessionActiveFor(String bookId) => _activeSession?.bookId == bookId;

  /// Drops the open-session marker without recording anything.
  ///
  /// Used when the book the session was open for leaves the shelf: there is
  /// nothing left to record it against.
  void dropActiveSession({required bool notify}) {
    if (_activeSession == null) return;
    _activeSession = null;
    if (notify) _host.notify();
  }

  /// Starts a reading session for [bookId].
  ///
  /// `startPage` is the book's current page — starting a session never resets
  /// progress — and `startedAt` is the current time. A WANT_TO_READ book moves
  /// through [onStartFromWantToRead] first, so the session always belongs to a
  /// book that is genuinely being read and no new reading status is
  /// introduced.
  ///
  /// Returns `false`, leaving state untouched, when:
  /// * a session is already open — V1 allows exactly one at a time, and the
  ///   reader is told to end it rather than having it silently overwritten;
  /// * the book is unknown or already FINISHED;
  /// * this backend has no session storage.
  Future<bool> startReadingSession(
    String bookId, {
    required ShelfBook? Function(String bookId) findBook,
    required Future<bool> Function(String bookId) onStartFromWantToRead,
  }) async {
    _host.clearFailure();
    final active = _activeSession;
    if (active != null) {
      // Deliberately a String, not a ShelfValidationError: the useful part of
      // this message is *which* book is blocking, and the typed enum carries
      // fixed copy. The friendly-error contract passes Strings through
      // unchanged.
      final title = findBook(active.bookId)?.title ?? 'another book';
      _host.fail(
        'A reading session for "$title" is still active. '
        'End it before starting a new one.',
      );
      return false;
    }
    final repo = _host.sessionRepository;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    final entry = findBook(bookId);
    if (entry == null) {
      _host.reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (entry.status == ReadingStatus.finished) {
      _host.reject(ShelfValidationError.bookFinished);
      return false;
    }

    // A WANT_TO_READ book goes through the existing legal transition first.
    var startPage = entry.currentPage;
    if (entry.status == ReadingStatus.wantToRead) {
      final moved = await onStartFromWantToRead(bookId);
      if (!moved) return false;
      final nowReading = findBook(bookId);
      if (nowReading == null) return false;
      startPage = nowReading.currentPage;
    }

    _host.clearFailure();
    _activeSession = ActiveReadingSession(
      bookId: bookId,
      startedAt: _host.nowUtc(),
      startPage: startPage,
    );
    _host.notify();
    return true;
  }

  /// Ends the open session, recording it as history exactly once.
  ///
  /// `endedAt` is the current time and `endPage` is the book's live
  /// `currentPage` (asked from the host), floor-bounded at the session's start
  /// page. A session that read no pages is still valid — the elapsed time is
  /// real.
  ///
  /// [endPageOverride] lets `finish` record the page the reader had actually
  /// reached before the finished transition snapped progress to the full page
  /// count. Sharing one code path keeps "persist exactly one session" true for
  /// every way a session can end.
  ///
  /// Returns `false` when nothing is open. That is not an error (there is
  /// nothing to report), so the failure slots are left alone.
  Future<bool> endReadingSession({
    required int? Function(String bookId) currentPageOf,
    int? endPageOverride,
  }) async {
    final active = _activeSession;
    if (active == null) return false;

    final repo = _host.sessionRepository;
    if (repo == null) {
      // No history storage, so there is nowhere to put this. Drop the marker
      // rather than stranding the reader in a permanently "reading" state.
      _host.reject(ShelfValidationError.unsupported);
      _activeSession = null;
      _host.notify();
      return false;
    }

    // `endedAt` must be strictly after `startedAt` for a valid session. With a
    // clock that has not advanced (or a device clock stepped back), record the
    // smallest honest duration instead of inventing real elapsed time or
    // rejecting a session the reader really did have.
    var endedAt = _host.nowUtc();
    if (!endedAt.isAfter(active.startedAt)) {
      endedAt = active.startedAt.add(const Duration(microseconds: 1));
    }

    final reached =
        endPageOverride ?? currentPageOf(active.bookId) ?? active.startPage;
    final endPage = reached < active.startPage ? active.startPage : reached;

    final ReadingSession session;
    try {
      session = ReadingSession(
        id: _nextLiveSessionId(active.bookId, active.startedAt, endedAt),
        bookId: active.bookId,
        startedAt: active.startedAt,
        endedAt: endedAt,
        startPage: active.startPage,
        endPage: endPage,
      );
    } on ArgumentError catch (e) {
      _host.fail(e);
      return false;
    }

    try {
      await repo.addSession(session);
    } catch (e) {
      // Storage refused the session: keep it open so the reader does not lose
      // the run they are in the middle of.
      _host.fail(e);
      return false;
    }

    _host.clearFailure();
    _activeSession = null;
    _host.notify();
    return true;
  }

  /// A live session's primary key.
  ///
  /// Derived from the book plus the start/end instants, so re-running the same
  /// sequence of actions reproduces the same id. The trailing counter keeps ids
  /// unique even when an injected clock returns identical start *and* end
  /// instants twice — a collision would otherwise fail the primary key and
  /// throw away the reader's session.
  String _nextLiveSessionId(
    String bookId,
    DateTime startedAt,
    DateTime endedAt,
  ) {
    final seq = _liveSessionSequence++;
    final start = startedAt.microsecondsSinceEpoch;
    final end = endedAt.microsecondsSinceEpoch;
    return '$bookId::session::$start::$end::$seq';
  }

  int _liveSessionSequence = 0;

  /// Every session ever recorded, oldest first. Empty when unsupported.
  ///
  /// Throws on a storage failure: a broken database answering "no history"
  /// would lie in every chart, so the failure is recorded and rethrown for the
  /// screen's error branch.
  Future<List<ReadingSession>> allSessions() => _readOrThrow(() async {
    final repo = _host.sessionRepository;
    if (repo == null) return const [];
    return repo.allSessions();
  });

  /// Records a session the reader is entering retrospectively (a notebook
  /// entry for yesterday's reading, say).
  ///
  /// This is deliberately separate from [startReadingSession]: a manual entry
  /// describes reading that already happened, whereas the live session is the
  /// thing currently in progress. They never share a slot, and a manual entry
  /// never displaces or closes the running session.
  ///
  /// Validation, all before anything is written:
  /// * [bookExists] — the book must be on the shelf;
  /// * [endTime] must be after [startTime];
  /// * pages must be non-negative and not move backwards.
  ///
  /// Returns `false` on rejection, with the typed validation reason set.
  Future<bool> addSession({
    required String bookId,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
    required bool bookExists,
    int? totalPages,
  }) async {
    final repo = _sessionRepoOrReject();
    if (repo == null) return false;
    if (!bookExists) {
      _host.reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (!_validateRange(
      startTime: startTime,
      endTime: endTime,
      startPage: startPage,
      endPage: endPage,
      totalPages: totalPages,
    )) {
      return false;
    }

    final ReadingSession session;
    try {
      session = ReadingSession(
        id: _host.ids.next('manual'),
        bookId: bookId,
        startedAt: startTime.toUtc(),
        endedAt: endTime.toUtc(),
        startPage: startPage,
        endPage: endPage,
      );
    } on ArgumentError catch (e) {
      _host.fail(e);
      return false;
    }

    try {
      await repo.addSession(session);
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Updates a persisted session's date, times and page range.
  ///
  /// Derived values are recomputed by the domain from the new fields, so the
  /// edit is immediately visible in history, analytics, the heatmap, the
  /// calendar, streaks and insights — there is no stored total to refresh.
  Future<bool> updateSession({
    required ReadingSession existing,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
    int? totalPages,
  }) async {
    final repo = _sessionRepoOrReject();
    if (repo == null) return false;
    if (!_validateRange(
      startTime: startTime,
      endTime: endTime,
      startPage: startPage,
      endPage: endPage,
      totalPages: totalPages,
    )) {
      return false;
    }

    final updated = existing.copyWith(
      startedAt: startTime.toUtc(),
      endedAt: endTime.toUtc(),
      startPage: startPage,
      endPage: endPage,
    );
    try {
      if (!await repo.updateSession(updated)) {
        _host.reject(ShelfValidationError.sessionNotFound);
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

  /// Deletes a persisted session.
  ///
  /// The caller is responsible for confirming first (see the history UI); this
  /// layer only performs the delete. Because every analytics read model is
  /// computed from storage on demand, the removal is immediately reflected
  /// everywhere — there is no cached counter to go stale.
  ///
  /// The running session has no row, so there is nothing for this to remove: a
  /// reader who wants to abandon a run in progress ends it, which records the
  /// pages and time actually reached.
  Future<bool> deleteSession(String id) async {
    final repo = _sessionRepoOrReject();
    if (repo == null) return false;
    try {
      final removed = await repo.deleteSession(id);
      if (!removed) {
        _host.reject(ShelfValidationError.sessionNotFound);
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

  /// One session by id, or `null`. A read failure is recorded and answered
  /// with `null`, which the update flow then reports as "not found" — the
  /// honest wording when the row cannot be proven to exist.
  Future<ReadingSession?> getSession(String id) async {
    final repo = _host.sessionRepository;
    if (repo == null) return null;
    try {
      return await repo.getSession(id);
    } catch (e) {
      _host.fail(e);
      return null;
    }
  }

  /// Every recorded session for [bookId], newest first.
  ///
  /// Always answered from persisted sessions, so a completed session reports
  /// the pages it actually covered no matter where the book's current page has
  /// since moved.
  Future<List<ReadingSession>> bookHistory(String bookId) =>
      _readOrThrow(() async {
        final repo = _host.sessionRepository;
        if (repo == null) return const [];
        return repo.sessionsForBook(bookId);
      });

  /// Recent sessions across the whole library, newest first.
  Future<List<ReadingSession>> recentHistory({int limit = 50}) =>
      _readOrThrow(() async {
        final repo = _host.sessionRepository;
        if (repo == null) return const [];
        return repo.recentSessions(limit: limit);
      });

  /// Sessions started within `[from, to]` inclusive, newest first.
  Future<List<ReadingSession>> historyInRange(DateTime from, DateTime to) =>
      _readOrThrow(() async {
        final repo = _host.sessionRepository;
        if (repo == null) return const [];
        return repo.sessionsInRange(from, to);
      });

  /// Per-day activity for the local days in `[from, to]`, ascending. Days with
  /// no reading are omitted.
  Future<List<DailyReadingActivity>> dailyActivity({
    required DateTime from,
    required DateTime to,
  }) => _readOrThrow(() async {
    final repo = _host.sessionRepository;
    if (repo == null) return const [];
    return repo.dailyActivity(from: from, to: to);
  });

  /// The whole history summary for one book, read on demand.
  Future<BookReadingHistory> bookStats(String bookId) async =>
      BookReadingHistory(bookId: bookId, sessions: await bookHistory(bookId));

  /// Real totals over every session ever recorded.
  ///
  /// Aggregate query, not a count of a truncated page — so a reader with
  /// thousands of sessions sees thousands, not the list length.
  ///
  /// Returns `null` when the backend has no session storage or the aggregate
  /// could not be read. `null` is deliberately distinct from an empty value: a
  /// storage failure must never render as a confident "0 sessions", which is a
  /// different and very wrong claim.
  Future<SessionTotals?> readingTotals() async {
    final repo = _host.sessionRepository;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return null;
    }
    try {
      return await repo.allTimeTotals();
    } catch (e) {
      _host.fail(e);
      return null;
    }
  }

  /// Shared time-range validation for manual session writes. Returns `true`
  /// when every constraint holds; otherwise the typed reason is recorded and
  /// `false` is returned.
  bool _validateRange({
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,

    /// The book's length, when it is known.
    ///
    /// A session that claims pages the book does not have is an impossible
    /// record, and because `pagesRead` is derived as `endPage - startPage` those
    /// pages are summed straight into every aggregate and per-book statistic.
    /// `null` means the length is unknown, in which case nothing can be
    /// enforced — an unknown length is not a ceiling.
    int? totalPages,
  }) {
    if (!endTime.isAfter(startTime)) {
      _host.reject(ShelfValidationError.endBeforeStart);
      return false;
    }
    if (startPage < 0 || endPage < 0) {
      _host.reject(ShelfValidationError.negativePage);
      return false;
    }
    if (endPage < startPage) {
      _host.reject(ShelfValidationError.endPageBeforeStartPage);
      return false;
    }
    if (totalPages != null && totalPages > 0) {
      if (startPage > totalPages || endPage > totalPages) {
        _host.reject(ShelfValidationError.pageBeyondBookLength);
        return false;
      }
    }
    return true;
  }

  /// The session repository, or `null` after reporting `unsupported`.
  ReadingSessionRepository? _sessionRepoOrReject() {
    final repo = _host.sessionRepository;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return null;
    }
    return repo;
  }

  /// Runs a read, recording and rethrowing any failure so a broken database
  /// can never render as a successful empty answer.
  Future<T> _readOrThrow<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (e) {
      _host.fail(e);
      Error.throwWithStackTrace(e, StackTrace.current);
    }
  }
}
