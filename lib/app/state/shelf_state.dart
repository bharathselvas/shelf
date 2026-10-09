import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/transfer/shelf_transfer_service.dart';
import '../../domain/models/book.dart';
import '../../domain/models/book_extras.dart';
import '../../domain/models/reading_activity.dart';
import '../../domain/models/reading_goal.dart';
import '../../domain/models/reading_insights.dart';
import '../../domain/models/reading_session.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/reading_streak.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/models/shelf_import.dart';
import '../../domain/models/user_profile.dart';
import '../../domain/repositories/book_content_repositories.dart';
import '../../domain/repositories/book_repository.dart';
import '../../domain/repositories/reading_goal_repository.dart';
import '../../domain/repositories/reading_session_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/shelf_repository.dart';
import '../../domain/services/reading_analytics_builder.dart';
import 'active_reading_session.dart';
import 'book_content.dart';
import 'shelf_id_generator.dart';
import 'shelf_validation.dart';

// `ShelfValidationError` is what [ShelfState.lastValidationError] returns, so
// callers should not have to know which file inside the state layer declares
// it.
export 'shelf_validation.dart';

/// Appearance options exposed by the Settings screen.
enum AppAppearance {
  light('Light'),
  dark('Dark'),
  system('System');

  const AppAppearance(this.label);

  final String label;

  ThemeMode get themeMode => switch (this) {
    AppAppearance.light => ThemeMode.light,
    AppAppearance.dark => ThemeMode.dark,
    AppAppearance.system => ThemeMode.system,
  };

  /// The stable identifier persisted in settings and in the export format.
  ///
  /// `system` means "follow the device", which is what this option has always
  /// mapped to — it was previously named `dynamic`, a misnomer that implied
  /// Material You dynamic colour rather than the device brightness. The stored
  /// string is part of the transfer format, so the legacy value is still
  /// accepted on read.
  String get storageKey => name;

  /// Resolves a persisted value, accepting the legacy `dynamic` spelling.
  static AppAppearance? fromStorageKey(String value) => switch (value) {
    'light' => AppAppearance.light,
    'dark' => AppAppearance.dark,
    'system' || 'dynamic' => AppAppearance.system,
    _ => null,
  };
}

/// Application state for Shelf.
///
/// This is the only state holder widgets talk to. It owns no data itself: books
/// come from [BookRepository], the library from [ShelfRepository] (identity
/// arrives as a [UserProfile] snapshot at composition time), and reading
/// activity from [ReadingSessionRepository] / [ReadingGoalRepository] /
/// the per-book content repositories. Transition *legality* (e.g. only READING
/// books finish, only one session may be open, a historical session must not
/// end before it starts) is enforced here; repositories only persist what they
/// are given.
///
/// Reads are synchronous from a cache mirrored out of the shelf repository;
/// every successful mutation reloads that cache and notifies listeners.
/// Failures never throw into widgets: expected rejections return `false`,
/// unexpected repository errors return `false` and are exposed via
/// [lastError]. Deliberately a plain [ChangeNotifier] — no state framework.
///
/// Deliberately **not** a single 2,000-line class: the parts that can be stated
/// as pure functions live in the domain ([ReadingAnalyticsBuilder],
/// [ReadingStreakCalculator], [ReadingInsightBuilder]) and the per-book
/// assembly lives in [BookContent]. What remains here is coordination and
/// error surface, which is the job the application layer is supposed to do.
class ShelfState extends ChangeNotifier {
  ShelfState({
    required this.shelfRepository,
    required this.bookRepository,
    required this.profile,
    this.readingGoal = 12,
    this.settingsRepository,
    this.transfer,
    this.sessionRepository,
    this.goalRepository,
    this.noteRepository,
    this.bookmarkRepository,
    this.quoteRepository,
    this.reviewRepository,
    DateTime Function()? nowFn,
    ShelfIdGenerator? idGenerator,
  }) : _nowFn = nowFn ?? DateTime.now,
       _ids = idGenerator ?? ShelfIdGenerator(nowFn: nowFn) {
    if (goalRepository != null &&
        (noteRepository == null ||
            bookmarkRepository == null ||
            quoteRepository == null ||
            reviewRepository == null)) {
      throw ArgumentError(
        'Reading goals and book content are configured together; supply all of '
        'goalRepository, noteRepository, bookmarkRepository, quoteRepository '
        'and reviewRepository, or none of them.',
      );
    }
  }

  final ShelfRepository shelfRepository;
  final BookRepository bookRepository;

  /// Durable preferences, when the current backend persists them. May be
  /// `null` (mock mode): the state then keeps its in-memory defaults.
  final SettingsRepository? settingsRepository;

  /// The export/import service, when the backend supports transferable
  /// backups (local mode). `null` in cloud modes, which is why the
  /// Settings data section can disable itself cleanly.
  final ShelfTransferService? transfer;

  /// Completed reading sessions and the history queries over them.
  ///
  /// `null` on a backend without session storage yet (the dormant Supabase
  /// mode). Every session operation then fails cleanly with [lastError]
  /// instead of throwing or pretending to have saved something.
  final ReadingSessionRepository? sessionRepository;

  /// Reading goals. Always provided together with the per-book content
  /// repositories; `null` on a backend that stores none of them.
  final ReadingGoalRepository? goalRepository;

  final BookNoteRepository? noteRepository;
  final BookmarkRepository? bookmarkRepository;
  final BookQuoteRepository? quoteRepository;
  final BookReviewRepository? reviewRepository;

  /// The readable clock. Injectable so session timestamps — and therefore the
  /// whole history — are deterministic under test. Always read UTC off this.
  final DateTime Function() _nowFn;

  final ShelfIdGenerator _ids;

  /// Cached mirror of the repository contents for synchronous reads.
  List<ShelfBook> _library = const [];

  /// Reader identity, resolved once at startup.
  final UserProfile profile;

  /// The legacy simple "books this year" target, kept for the Settings quick
  /// control. Its progress is still derived from real finished books.
  int readingGoal;

  /// True once the initial shelf snapshot has loaded.
  bool _initialized = false;
  bool get initialized => _initialized;

  /// Startup failure, if [init] could not load the shelf. Null otherwise.
  Object? _initError;
  Object? get initError => _initError;

  /// The most recent unexpected repository failure, or `null` when the last
  /// operation behaved. Expected rejections (duplicate, illegal transition,
  /// unknown book) return `false` without touching this.
  Object? _lastError;
  Object? get lastError => _lastError;

  /// A reader-facing validation message from the last rejected operation, or
  /// `null`. Distinct from [lastError], which is for diagnostics.
  ShelfValidationError? _lastValidationError;
  ShelfValidationError? get lastValidationError => _lastValidationError;

  /// The message to show after a failed mutation: a specific validation reason
  /// when there was one, otherwise a plain-language rendering of the last
  /// error. Never a raw SQLite message.
  String? get lastFailureMessage {
    if (_lastValidationError != null) return _lastValidationError!.message;
    if (_lastError == null) return null;
    return _friendlyError(_lastError!);
  }

  bool _disposed = false;

  /// Monotonic counter, bumped on every notification.
  ///
  /// Screens that load data asynchronously cannot rely on the notification
  /// alone: by the time their future resolves the shelf may have changed again.
  /// They compare this value before and after a load and re-fetch when it moved,
  /// which keeps derived panels (analytics, goals, streaks) from showing figures
  /// that no longer match the library.
  int _revision = 0;
  int get revision => _revision;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    _revision++;
    notifyListeners();
  }

  AppAppearance _appearance = AppAppearance.light;

  AppAppearance get appearance => _appearance;

  set appearance(AppAppearance value) {
    if (_appearance == value) return;
    _appearance = value;
    final repo = settingsRepository;
    if (repo != null) {
      unawaited(repo.setAppearance(value.storageKey));
    }
    _notify();
  }

  /// Loads the initial shelf snapshot. Called once by the composition root
  /// before the first frame; safe to retry after a failure.
  Future<void> init() async {
    try {
      await _loadSettings();
      _library = await shelfRepository.getShelf();
      _initialized = true;
      _initError = null;
    } catch (e) {
      _initError = e;
    }
    _notify();
  }

  /// Re-reads everything after a wholesale change (import).
  Future<void> reloadFromStorage() async {
    try {
      await _loadSettings();
      _library = await shelfRepository.getShelf();
    } catch (e) {
      _lastError = e;
    }
    _notify();
  }

  Future<void> _loadSettings() async {
    final repo = settingsRepository;
    if (repo == null) return;
    final settings = await repo.getSettings();
    readingGoal = settings.readingGoal;
    _appearance =
        AppAppearance.fromStorageKey(settings.appearance) ?? _appearance;
  }

  /// The reader's current local time. Every date comparison in the app is made
  /// against this, so "today" means the reader's today.
  DateTime get nowLocal => _nowFn().toLocal();

  // ------------------------------------------------------- export / import

  /// Exports the whole library as the portable, versioned JSON backup.
  Future<String> exportJson() {
    final transfer = this.transfer;
    if (transfer == null) {
      throw StateError('Data export is not available in this mode.');
    }
    return transfer.exportJson();
  }

  /// Validates a backup without writing anything.
  Future<ShelfImportData> prepareImport(String json) {
    final transfer = this.transfer;
    if (transfer == null) {
      throw StateError('Data import is not available in this mode.');
    }
    return Future.value(transfer.parseImport(json));
  }

  /// Applies a validated backup atomically, then refreshes the cache.
  Future<void> applyImport(ShelfImportData data) async {
    final transfer = this.transfer;
    if (transfer == null) {
      throw StateError('Data import is not available in this mode.');
    }
    await transfer.applyImport(data);
    await reloadFromStorage();
  }

  bool get canTransferData => transfer != null;

  Future<void> _reload() async {
    _library = await shelfRepository.getShelf();
    _notify();
  }

  /// Runs a repository mutation, keeping the cache and listeners coherent:
  /// `false` (expected rejection or unexpected error) changes nothing and
  /// notifies no one; `true` reloads and notifies exactly once.
  Future<bool> _mutate(Future<bool> Function() operation) async {
    _lastError = null;
    _lastValidationError = null;
    bool applied;
    try {
      applied = await operation();
    } catch (e) {
      _lastError = e;
      return false;
    }
    if (!applied) return false;
    try {
      await _reload();
    } catch (e) {
      _lastError = e;
      return false;
    }
    return true;
  }

  // ---------------------------------------------------------------- queries

  /// The user's library.
  List<ShelfBook> get allBooks => List.unmodifiable(_library);

  int get bookCount => _library.length;

  List<ShelfBook> _withStatus(ReadingStatus status) =>
      _library.where((b) => b.status == status).toList();

  List<ShelfBook> get wantToReadBooks => _withStatus(ReadingStatus.wantToRead);

  List<ShelfBook> get readingBooks => _withStatus(ReadingStatus.reading);

  List<ShelfBook> get finishedBooks => _withStatus(ReadingStatus.finished);

  /// The book Home and Profile treat as "current", or `null` when nothing is
  /// being read.
  ///
  /// A non-empty shelf with no READING book is a normal state (e.g. only
  /// Want to Read), so this must return `null` rather than throw.
  ShelfBook? get currentlyReading {
    for (final entry in _library) {
      if (entry.status == ReadingStatus.reading) return entry;
    }
    return null;
  }

  ShelfBook? bookById(String id) {
    for (final entry in _library) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  bool contains(String id) => bookById(id) != null;

  /// Catalogue search, delegated to the book repository.
  Future<List<Book>> searchBooks(String query) => bookRepository.searchBooks(query);

  /// Whole catalogue, e.g. for the search sheet's initial list.
  Future<List<Book>> getCatalogue() => bookRepository.getCatalogue();

  /// Books shown in the decorative spine row, capped so the row stays legible.
  List<ShelfBook> get spineBooks =>
      _library.length <= 7 ? allBooks : _library.take(7).toList();

  /// Total pages across every book the reader has progressed through.
  ///
  /// This is *shelf progress*, not reading activity — the pages a book is at.
  /// Real "pages read" comes from sessions (see [analytics]); conflating the
  /// two would make a book appear read before it was opened.
  int get totalPagesRead =>
      _library.fold(0, (sum, b) => sum + b.currentPage);

  /// Average page count across finished books, or `0` when none are finished.
  int get averageFinishedPages {
    final finished = finishedBooks;
    if (finished.isEmpty) return 0;
    final total = finished.fold(0, (sum, b) => sum + (b.totalPages ?? 0));
    return total ~/ finished.length;
  }

  /// Longest book in the library, or `null` when empty.
  Book? get longestBook {
    if (_library.isEmpty) return null;
    return _library
        .reduce((a, b) => (b.totalPages ?? 0) > (a.totalPages ?? 0) ? b : a)
        .book;
  }

  /// Real genre counts across the library, highest first, ties broken by name so
  /// the order is stable. Used by Analytics so it never has to invent numbers.
  Map<String, int> genreCounts() {
    final counts = <String, int>{};
    for (final entry in _library) {
      for (final genre in entry.genres) {
        counts[genre] = (counts[genre] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return {for (final e in sorted) e.key: e.value};
  }

  // --------------------------------------------------------- reading sessions

  /// The one reading session currently open, or `null` when idle.
  ///
  /// In-memory only, by design: a session is persisted exactly once, when it
  /// ends. Keeping the open marker in memory means a force-kill can never
  /// leave behind a phantom "active" session pointing at stale state, and a
  /// half-finished session is never counted as history. It survives ordinary
  /// state changes and navigation because the state object outlives them.
  ActiveReadingSession? get activeSession => _activeSession;
  ActiveReadingSession? _activeSession;

  /// Whether [bookId] is the book currently being read in a session.
  bool isSessionActiveFor(String bookId) => _activeSession?.bookId == bookId;

  /// Whether this backend can record reading sessions at all.
  bool get sessionsSupported => sessionRepository != null;

  /// Whether this backend stores goals and per-book reader content.
  bool get libraryContentSupported => goalRepository != null;

  /// Starts a reading session for [bookId].
  ///
  /// `startPage` is the book's current page — starting a session never resets
  /// progress — and `startedAt` is the current time. A WANT_TO_READ book goes
  /// through the existing legal transition ([startReading]); no new reading
  /// status is introduced.
  ///
  /// Returns `false`, leaving state untouched, when:
  /// * a session is already open — V1 allows exactly one at a time, and the
  ///   reader is told to end it rather than having it silently overwritten;
  /// * the book is unknown or already FINISHED;
  /// * this backend has no session storage.
  Future<bool> startReadingSession(String bookId) async {
    if (_activeSession != null) {
      _lastError =
          'A reading session for "${bookById(_activeSession!.bookId)?.title ?? 'another book'}" '
          'is still active. End it before starting a new one.';
      return false;
    }
    if (sessionRepository == null) {
      _lastError = 'Reading sessions are not available on this backend.';
      return false;
    }
    final entry = bookById(bookId);
    if (entry == null) return false;
    if (entry.status == ReadingStatus.finished) return false;

    // A WANT_TO_READ book goes through the existing legal transition first, so
    // the session always belongs to a book that is genuinely being read.
    var startPage = entry.currentPage;
    if (entry.status == ReadingStatus.wantToRead) {
      final moved = await startReading(bookId);
      if (!moved) return false;
      final nowReading = bookById(bookId);
      if (nowReading == null) return false;
      startPage = nowReading.currentPage;
    }

    _lastError = null;
    _lastValidationError = null;
    _activeSession = ActiveReadingSession(
      bookId: bookId,
      startedAt: _nowFn().toUtc(),
      startPage: startPage,
    );
    _notify();
    return true;
  }

  /// Ends the open session, recording it as history exactly once.
  ///
  /// `endedAt` is the current time and `endPage` is the book's live
  /// `currentPage`, floor-bounded at the session's start page: moving the
  /// stepper backwards mid-session records zero pages rather than a negative
  /// one the reader never achieved. A session that read no pages is still
  /// valid — the elapsed time is real.
  ///
  /// Returns `false` when nothing is open. That is not an error (there is
  /// nothing to report), so [lastError] is left alone.
  Future<bool> endReadingSession() => _closeActiveSession();

  /// Builds, persists and clears the open session.
  ///
  /// [endPageOverride] lets [finish] record the page the reader had actually
  /// reached before the finished transition snapped progress to the full page
  /// count. Sharing one code path keeps "persist exactly one session" true for
  /// every way a session can end.
  Future<bool> _closeActiveSession({int? endPageOverride}) async {
    final active = _activeSession;
    if (active == null) return false;

    if (sessionRepository == null) {
      // No history storage, so there is nowhere to put this. Drop the marker
      // rather than stranding the reader in a permanently "reading" state.
      _lastError = 'Reading sessions are not available on this backend.';
      _activeSession = null;
      _notify();
      return false;
    }

    // `endedAt` must be strictly after `startedAt` for a valid session. With a
    // clock that has not advanced (or a device clock stepped back), record the
    // smallest honest duration instead of inventing real elapsed time or
    // rejecting a session the reader really did have.
    var endedAt = _nowFn().toUtc();
    if (!endedAt.isAfter(active.startedAt)) {
      endedAt = active.startedAt.add(const Duration(microseconds: 1));
    }

    final book = bookById(active.bookId);
    final reached = endPageOverride ?? book?.currentPage ?? active.startPage;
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
      _lastError = e;
      return false;
    }

    try {
      await sessionRepository!.addSession(session);
    } catch (e) {
      // Storage refused the session: keep it open so the reader does not lose
      // the run they are in the middle of.
      _lastError = e;
      return false;
    }

    _lastError = null;
    _lastValidationError = null;
    _activeSession = null;
    _notify();
    return true;
  }

  /// A live session's primary key.
  ///
  /// Derived from the book plus the start/end instants, so re-running the same
  /// sequence of actions reproduces the same id. The trailing counter keeps ids
  /// unique even when an injected clock returns identical start *and* end
  /// instants twice — a collision would otherwise fail the primary key and
  /// throw away the reader's session.
  String _nextLiveSessionId(String bookId, DateTime startedAt, DateTime endedAt) {
    final seq = _liveSessionSequence++;
    final start = startedAt.microsecondsSinceEpoch;
    final end = endedAt.microsecondsSinceEpoch;
    return '$bookId::session::$start::$end::$seq';
  }

  int _liveSessionSequence = 0;

  /// Every session ever recorded, oldest first. Empty when unsupported.
  Future<List<ReadingSession>> allSessions() async {
    final repo = sessionRepository;
    if (repo == null) return const [];
    try {
      return await repo.allSessions();
    } catch (e) {
      _lastError = e;
      return const [];
    }
  }

  // -------------------------------------------------- historical session CRUD

  /// Records a session the reader is entering retrospectively (a notebook
  /// entry for yesterday's reading, say).
  ///
  /// This is deliberately separate from [startReadingSession]: a manual entry
  /// describes reading that already happened, whereas the live session is the
  /// thing currently in progress. They never share a slot, and a manual entry
  /// never displaces or closes the running session.
  ///
  /// Validation, all before anything is written:
  /// * the book must be on the shelf;
  /// * [endTime] must be after [startTime];
  /// * pages must be non-negative and not move backwards.
  ///
  /// Returns `false` on rejection, with [lastValidationError] set to a
  /// reader-facing reason. Derived `pagesRead` and duration come from the
  /// [ReadingSession] the domain builds, so they cannot disagree with the
  /// recorded range.
  Future<bool> addSession({
    required String bookId,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
  }) async {
    final repo = sessionRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (bookById(bookId) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (!endTime.isAfter(startTime)) {
      _reject(ShelfValidationError.endBeforeStart);
      return false;
    }
    if (startPage < 0 || endPage < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    if (endPage < startPage) {
      _reject(ShelfValidationError.endPageBeforeStartPage);
      return false;
    }

    final ReadingSession session;
    try {
      session = ReadingSession(
        id: _ids.next('manual'),
        bookId: bookId,
        startedAt: startTime.toUtc(),
        endedAt: endTime.toUtc(),
        startPage: startPage,
        endPage: endPage,
      );
    } on ArgumentError catch (e) {
      _lastError = e;
      return false;
    }

    try {
      await repo.addSession(session);
    } catch (e) {
      _lastError = e;
      return false;
    }
    _lastError = null;
    _lastValidationError = null;
    _notify();
    return true;
  }

  /// Updates a persisted session's date, times and page range.
  ///
  /// Derived values are recomputed by the domain from the new fields, so the
  /// edit is immediately visible in history, analytics, the heatmap, the
  /// calendar, streaks and insights — there is no stored total to refresh.
  Future<bool> updateSession({
    required String id,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
  }) async {
    final repo = sessionRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    final existing = await getSession(id);
    if (existing == null) {
      _reject(ShelfValidationError.sessionNotFound);
      return false;
    }
    if (!endTime.isAfter(startTime)) {
      _reject(ShelfValidationError.endBeforeStart);
      return false;
    }
    if (startPage < 0 || endPage < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    if (endPage < startPage) {
      _reject(ShelfValidationError.endPageBeforeStartPage);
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
        _reject(ShelfValidationError.sessionNotFound);
        return false;
      }
    } catch (e) {
      _lastError = e;
      return false;
    }
    _lastError = null;
    _lastValidationError = null;
    _notify();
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
    final repo = sessionRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      final removed = await repo.deleteSession(id);
      if (!removed) {
        _reject(ShelfValidationError.sessionNotFound);
        return false;
      }
    } catch (e) {
      _lastError = e;
      return false;
    }
    _lastError = null;
    _lastValidationError = null;
    _notify();
    return true;
  }

  /// One session by id, or `null`.
  Future<ReadingSession?> getSession(String id) async {
    final repo = sessionRepository;
    if (repo == null) return null;
    try {
      return await repo.getSession(id);
    } catch (e) {
      _lastError = e;
      return null;
    }
  }

  // -------------------------------------------------------- reading history

  /// Every recorded session for [bookId], newest first.
  ///
  /// Always answered from persisted sessions, so a completed session reports
  /// the pages it actually covered no matter where the book's current page has
  /// since moved.
  Future<List<ReadingSession>> bookHistory(String bookId) async {
    final repo = sessionRepository;
    if (repo == null) return const [];
    try {
      return await repo.sessionsForBook(bookId);
    } catch (e) {
      _lastError = e;
      return const [];
    }
  }

  /// Recent sessions across the whole library, newest first.
  Future<List<ReadingSession>> recentHistory({int limit = 50}) async {
    final repo = sessionRepository;
    if (repo == null) return const [];
    try {
      return await repo.recentSessions(limit: limit);
    } catch (e) {
      _lastError = e;
      return const [];
    }
  }

  /// Sessions started within `[from, to]` inclusive, newest first.
  Future<List<ReadingSession>> historyInRange(
    DateTime from,
    DateTime to,
  ) async {
    final repo = sessionRepository;
    if (repo == null) return const [];
    try {
      return await repo.sessionsInRange(from, to);
    } catch (e) {
      _lastError = e;
      return const [];
    }
  }

  /// Per-day activity for the local days in `[from, to]`, ascending. Days with
  /// no reading are omitted.
  Future<List<DailyReadingActivity>> dailyActivity({
    required DateTime from,
    required DateTime to,
  }) async {
    final repo = sessionRepository;
    if (repo == null) return const [];
    try {
      return await repo.dailyActivity(from: from, to: to);
    } catch (e) {
      _lastError = e;
      return const [];
    }
  }

  /// The whole history summary for one book, read on demand.
  Future<BookReadingHistory> bookStats(String bookId) async =>
      BookReadingHistory(bookId: bookId, sessions: await bookHistory(bookId));

  // ---------------------------------------------------------------- analytics

  /// The analytics snapshot for [period].
  ///
  /// Loads the reader's full session history once and derives every read model
  /// from it, so switching period genuinely changes the numbers and the period
  /// selectors cannot disagree with each other.
  Future<ReadingAnalytics> analytics(AnalyticsPeriod period) async {
    final sessions = await allSessions();
    if (sessions.isEmpty) {
      return ReadingAnalytics.empty(now: nowLocal);
    }
    return ReadingAnalyticsBuilder.build(
      allSessions: sessions,
      library: _library,
      period: period,
      nowLocal: nowLocal,
    );
  }

  /// Current and longest reading streaks, derived from every completed session.
  Future<ReadingStreak> streak() async {
    final sessions = await allSessions();
    if (sessions.isEmpty) return ReadingStreak.empty;
    return ReadingStreakCalculator.calculate(
      sessions.map((s) => s.startedAt.toLocal()),
      nowLocal: nowLocal,
    );
  }

  /// Deterministic insights over the reader's real reading. Empty when there is
  /// not enough data to support any of them — see
  /// [ReadingInsightBuilder].
  Future<List<ReadingInsight>> insights() async {
    final sessions = await allSessions();
    if (sessions.isEmpty || _library.isEmpty) return const [];
    final snapshot = ReadingAnalyticsBuilder.build(
      allSessions: sessions,
      library: _library,
      period: AnalyticsPeriod.allTime,
      nowLocal: nowLocal,
    );
    final currentStreak = ReadingStreakCalculator.calculate(
      sessions.map((s) => s.startedAt.toLocal()),
      nowLocal: nowLocal,
    );
    return ReadingInsightBuilder.build(
      analytics: snapshot,
      streak: currentStreak,
      library: _library,
      booksById: booksByIdOf(_library),
      nowLocal: nowLocal,
    );
  }

  // ------------------------------------------------------------------- goals

  /// Every stored goal, newest period first.
  Future<List<ReadingGoal>> goals() async {
    final repo = goalRepository;
    if (repo == null) return const [];
    try {
      return await repo.getGoals();
    } catch (e) {
      _lastError = e;
      return const [];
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
    final repo = goalRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (target < 1) {
      _reject(ShelfValidationError.invalidGoalTarget);
      return false;
    }
    final goal = ReadingGoal(
      id: _ids.next('goal'),
      type: type,
      target: target,
      year: year ?? nowLocal.year,
      month: type.isMonthly ? (month ?? nowLocal.month) : null,
    );
    try {
      await repo.upsertGoal(goal);
    } catch (e) {
      _lastError = e;
      return false;
    }
    _lastError = null;
    _lastValidationError = null;
    _notify();
    return true;
  }

  /// Deletes a goal by id.
  Future<bool> deleteGoal(String id) async {
    final repo = goalRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      if (!await repo.deleteGoal(id)) return false;
    } catch (e) {
      _lastError = e;
      return false;
    }
    _lastError = null;
    _lastValidationError = null;
    _notify();
    return true;
  }

  /// Real progress for every stored goal.
  ///
  /// Books come from the shelf's FINISHED entries; pages come from recorded
  /// sessions. Nothing is incremented by hand, so progress cannot drift.
  Future<List<GoalProgress>> goalProgress({DateTime? at}) async {
    final goals = await this.goals();
    if (goals.isEmpty) return const [];
    final sessions = await allSessions();

    return goals
        .map((goal) => GoalProgress(
              goal: goal,
              current: goal.type.countsBooks
                  ? _finishedReadWithin(sessions, goal.periodStart, goal.periodEnd)
                  : _pagesReadWithin(sessions, goal.periodStart, goal.periodEnd),
            ))
        .toList();
  }

  /// Finished books with at least one session inside `[from, to)`.
  ///
  /// The shelf records current status, not a finish date, so a book can only be
  /// attributed to a period when its reading activity falls inside it. That is
  /// the strongest claim the stored data supports, and it is never inflated:
  /// a finished book with no sessions counts for no period rather than for all.
  int _finishedReadWithin(
    List<ReadingSession> sessions,
    DateTime from,
    DateTime to,
  ) {
    final finishedIds = <String>{
      for (final entry in _library)
        if (entry.isFinished) entry.id,
    };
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
  int _pagesReadWithin(
    List<ReadingSession> sessions,
    DateTime from,
    DateTime to,
  ) => sessions.where((session) {
    final local = session.startedAt.toLocal();
    return !local.isBefore(from) && local.isBefore(to);
  }).fold(0, (sum, session) => sum + session.pagesRead);

  // ---------------------------------------------------------- book content

  /// Everything the reader has recorded about one book.
  Future<BookContent> bookContent(String bookId) async {
    final notes = noteRepository;
    final bookmarks = bookmarkRepository;
    final quotes = quoteRepository;
    final reviews = reviewRepository;
    if (notes == null ||
        bookmarks == null ||
        quotes == null ||
        reviews == null) {
      return BookContent(bookId: bookId);
    }
    try {
      return BookContent(
        bookId: bookId,
        notes: await notes.notesForBook(bookId),
        bookmarks: await bookmarks.bookmarksForBook(bookId),
        quotes: await quotes.quotesForBook(bookId),
        review: await reviews.reviewForBook(bookId),
      );
    } catch (e) {
      _lastError = e;
      return BookContent(bookId: bookId);
    }
  }

  /// Adds a note. Blank text and negative pages are rejected before storage.
  Future<bool> addNote({
    required String bookId,
    required String text,
    int? page,
  }) async {
    final repo = noteRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (bookById(bookId) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (text.trim().isEmpty) {
      _reject(ShelfValidationError.emptyText);
      return false;
    }
    if (page != null && page < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    final now = _nowFn().toUtc();
    try {
      await repo.addNote(
        Note(
          id: _ids.next('note'),
          bookId: bookId,
          text: text,
          page: page,
          createdAt: now,
          updatedAt: now,
        ),
      );
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  /// Edits an existing note.
  Future<bool> updateNote({
    required String id,
    required String text,
    int? page,
  }) async {
    final repo = noteRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (text.trim().isEmpty) {
      _reject(ShelfValidationError.emptyText);
      return false;
    }
    if (page != null && page < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    final existing = await repo.getNote(id);
    if (existing == null) return false;
    try {
      await repo.updateNote(
        existing.copyWith(
          text: text,
          page: page,
          clearPage: page == null,
          updatedAt: _nowFn().toUtc(),
        ),
      );
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  /// Deletes a note.
  Future<bool> deleteNote(String id) =>
      _deleteFrom(noteRepository?.deleteNote, id, 'note');

  /// Adds a page bookmark, refusing a second bookmark on the same page.
  Future<bool> addBookmark({
    required String bookId,
    required int page,
    String? label,
  }) async {
    final repo = bookmarkRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (bookById(bookId) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (page < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    if (await repo.bookmarkAt(bookId, page) != null) {
      _reject(ShelfValidationError.duplicateBookmark);
      return false;
    }
    try {
      await repo.addBookmark(
        Bookmark(
          id: _ids.next('bm'),
          bookId: bookId,
          page: page,
          label: label,
          createdAt: _nowFn().toUtc(),
        ),
      );
    } on DuplicateBookmarkException {
      _reject(ShelfValidationError.duplicateBookmark);
      return false;
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  /// Deletes a bookmark.
  Future<bool> deleteBookmark(String id) =>
      _deleteFrom(bookmarkRepository?.deleteBookmark, id, 'bookmark');

  /// Adds a saved quote. Never blank.
  Future<bool> addQuote({
    required String bookId,
    required String text,
    int? page,
  }) async {
    final repo = quoteRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (bookById(bookId) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (text.trim().isEmpty) {
      _reject(ShelfValidationError.emptyText);
      return false;
    }
    if (page != null && page < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    final now = _nowFn().toUtc();
    try {
      await repo.addQuote(
        Quote(
          id: _ids.next('quote'),
          bookId: bookId,
          text: text,
          page: page,
          createdAt: now,
          updatedAt: now,
        ),
      );
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  /// Edits a saved quote.
  Future<bool> updateQuote({
    required String id,
    required String text,
    int? page,
  }) async {
    final repo = quoteRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (text.trim().isEmpty) {
      _reject(ShelfValidationError.emptyText);
      return false;
    }
    if (page != null && page < 0) {
      _reject(ShelfValidationError.negativePage);
      return false;
    }
    final existing = await repo.getQuote(id);
    if (existing == null) return false;
    try {
      await repo.updateQuote(
        existing.copyWith(
          text: text,
          page: page,
          clearPage: page == null,
          updatedAt: _nowFn().toUtc(),
        ),
      );
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  /// Deletes a quote.
  Future<bool> deleteQuote(String id) =>
      _deleteFrom(quoteRepository?.deleteQuote, id, 'quote');

  /// Creates or replaces the reader's rating and optional review for a book.
  Future<bool> setReview({
    required String bookId,
    required int rating,
    String? review,
  }) async {
    final repo = reviewRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    if (bookById(bookId) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (rating < 1 || rating > 5) {
      _reject(ShelfValidationError.invalidGoalTarget);
      return false;
    }
    final now = _nowFn().toUtc();
    final existing = await repo.reviewForBook(bookId);
    try {
      await repo.setReview(
        Review(
          bookId: bookId,
          rating: rating,
          review: review,
          // Preserve the original creation time when editing, so "rated on"
          // stays truthful.
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        ),
      );
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  /// Removes the rating/review for a book.
  Future<bool> deleteReview(String bookId) async {
    final repo = reviewRepository;
    if (repo == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      if (!await repo.deleteReview(bookId)) return false;
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  Future<bool> _deleteFrom(
    Future<bool> Function(String)? operation,
    String id,
    String kind,
  ) async {
    if (operation == null) {
      _reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      if (!await operation(id)) return false;
    } catch (e) {
      _lastError = e;
      return false;
    }
    _clearFailure();
    _notify();
    return true;
  }

  // --------------------------------------------------------------- mutations

  /// Adds [book] to the library as WANT_TO_READ.
  ///
  /// Returns `false` (and changes nothing) when the book is already shelved, so
  /// the shelf can never contain duplicates.
  Future<bool> addBook(Book book) async =>
      _mutate(() => shelfRepository.addBook(book));

  /// WANT_TO_READ -> READING.
  ///
  /// Returns `false` if the book is missing or not waiting to be read.
  Future<bool> startReading(String id) async {
    final entry = bookById(id);
    if (entry == null || entry.status != ReadingStatus.wantToRead) {
      return false;
    }
    return _mutate(() => shelfRepository.updateStatus(id, ReadingStatus.reading));
  }

  /// READING -> FINISHED, snapping progress to the full page count.
  ///
  /// When a reading session is open for this book it is closed here, as part of
  /// the same user action: one session, persisted once, no second row and no
  /// duplicate history. A session open for a *different* book is untouched.
  ///
  /// Returns `false` if the book is missing or was not being read; in that case
  /// the open session simply stays open.
  Future<bool> finish(String id) async {
    final entry = bookById(id);
    if (entry == null || entry.status != ReadingStatus.reading) return false;

    // Captured before the transition: finishing snaps progress to the full page
    // count, but a book with an unknown page count resets to page 0 — and a
    // session should still report the pages the reader genuinely got through.
    final sessionWasOpen = isSessionActiveFor(id);
    final pageAtFinish = entry.currentPage;

    final applied = await _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.finished),
    );
    if (!applied) return false;

    if (sessionWasOpen) {
      await _closeActiveSession(endPageOverride: pageAtFinish);
    }
    return true;
  }

  /// Moves a book back to WANT_TO_READ. Kept out of the primary flow but needed
  /// so a mis-added book is not permanently stuck in the shelf.
  ///
  /// An open session for this book is closed first, at the page reached so far,
  /// so resetting progress cannot silently swallow a run already in progress.
  Future<bool> moveToWantToRead(String id) async {
    final entry = bookById(id);
    if (entry == null || entry.status == ReadingStatus.wantToRead) {
      return false;
    }
    if (isSessionActiveFor(id)) {
      await _closeActiveSession();
    }
    return _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.wantToRead),
    );
  }

  /// Sets the current page, clamped to `0..totalPages`.
  ///
  /// This is progress only. It deliberately does *not* open or extend a
  /// reading session: a page change is not evidence of a reading session, and
  /// history must never be fabricated from a progress edit.
  ///
  /// Returns `false` when the book is not on the shelf.
  Future<bool> updatePage(String id, int page) async {
    if (bookById(id) == null) return false;
    return _mutate(() => shelfRepository.updateProgress(id, page));
  }

  /// Removes a book from the library entirely.
  ///
  /// Its recorded sessions, notes, bookmarks, quotes and review go with it:
  /// every one of those tables cascades on delete, so no reader content can
  /// outlive the book it describes. Any session that was open for this book is
  /// dropped too — there would be nothing left to record it against.
  ///
  /// Returns `false` when the book is not on the shelf.
  Future<bool> removeBook(String id) async {
    final removed = await _mutate(() => shelfRepository.removeBook(id));
    if (removed && isSessionActiveFor(id)) {
      _activeSession = null;
      _notify();
    }
    return removed;
  }

  /// Sets the legacy simple annual books target. Values below 1 are rejected.
  ///
  /// Kept as a quick control in Settings; the richer per-period goals live in
  /// [ReadingGoal] and are edited on their own screen.
  void setReadingGoal(int goal) {
    if (goal < 1 || goal == readingGoal) return;
    readingGoal = goal;
    final repo = settingsRepository;
    if (repo != null) {
      unawaited(repo.setReadingGoal(goal));
    }
    _notify();
  }

  // ----------------------------------------------------------------- errors

  void _reject(ShelfValidationError error) {
    _lastValidationError = error;
    _lastError = null;
  }

  void _clearFailure() {
    _lastError = null;
    _lastValidationError = null;
  }

  /// A plain-language description of a repository failure.
  ///
  /// Raw driver messages ("UNIQUE constraint failed: bookmarks.book_id,
  /// bookmarks.page") are never shown to a reader: they leak schema names and
  /// read as a crash. The underlying error is still preserved on [lastError] for
  /// logging.
  static String _friendlyError(Object error) {
    if (error is ShelfImportException) return error.message;
    final text = error.toString().toLowerCase();
    if (text.contains('constraint')) {
      return 'That change conflicts with something already saved.';
    }
    if (text.contains('no such table') || text.contains('no such column')) {
      return 'Your library could not be read. Try restarting the app.';
    }
    if (text.contains('database') || text.contains('sqlite')) {
      return 'Could not reach your local library. Please try again.';
    }
    return 'Something went wrong. Please try again.';
  }
}

/// Exposes [ShelfState] to the widget tree and rebuilds dependents on change.
///
/// A plain `InheritedNotifier` — deliberately no third-party state package.
class ShelfScope extends InheritedNotifier<ShelfState> {
  const ShelfScope({super.key, required ShelfState state, required super.child})
    : super(notifier: state);

  /// The shared state. Depends on this widget, so callers rebuild on change.
  static ShelfState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ShelfScope>();
    assert(scope != null, 'No ShelfScope found in context');
    return scope!.notifier!;
  }

  /// Reads the shared state without subscribing to rebuilds. For callbacks.
  static ShelfState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ShelfScope>();
    assert(scope != null, 'No ShelfScope found in context');
    return scope!.notifier!;
  }
}