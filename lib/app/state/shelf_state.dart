import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models/book.dart';
import '../../domain/models/reading_session.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/models/user_profile.dart';
import '../../domain/repositories/book_repository.dart';
import '../../domain/repositories/reading_session_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/shelf_repository.dart';
import '../../data/transfer/shelf_transfer_service.dart';
import '../../domain/models/shelf_import.dart';
import 'active_reading_session.dart';

/// Appearance options exposed by the Settings screen.
enum AppAppearance {
  light('Light'),
  dark('Dark'),
  dynamic('Dynamic');

  const AppAppearance(this.label);

  final String label;

  ThemeMode get themeMode => switch (this) {
    AppAppearance.light => ThemeMode.light,
    AppAppearance.dark => ThemeMode.dark,
    AppAppearance.dynamic => ThemeMode.system,
  };
}

/// Application state for Shelf.
///
/// This is the only state holder widgets talk to. It owns no data itself:
/// books come from [BookRepository], the library from [ShelfRepository]
/// (identity arrives as a [UserProfile] snapshot at composition time) and
/// reading history from [ReadingSessionRepository]. Transition *legality*
/// (e.g. only READING books finish, only one session may be open) is enforced
/// here; the repositories only persist what they are given.
///
/// Reads are synchronous from a cache mirrored out of the shelf repository;
/// every successful mutation reloads that cache and notifies listeners.
/// Failures never throw into widgets: expected rejections return `false`,
/// unexpected repository errors return `false` and are exposed via
/// [lastError]. Deliberately a plain [ChangeNotifier] — no state framework.
class ShelfState extends ChangeNotifier {
  ShelfState({
    required this.shelfRepository,
    required this.bookRepository,
    required this.profile,
    this.readingGoal = 12,
    this.settingsRepository,
    this.transfer,
    this.sessionRepository,
    DateTime Function()? nowFn,
  }) : _nowFn = nowFn ?? DateTime.now;

  final ShelfRepository shelfRepository;
  final BookRepository bookRepository;

  /// Durable preferences, when the current backend persists them. May be
  /// `null` (mock mode): the state then keeps its in-memory defaults.
  final SettingsRepository? settingsRepository;

  /// The export/import service, when the backend supports transferable
  /// backups (local mode). `null` in mock or cloud modes, which is why the
  /// Settings data section can disable itself cleanly.
  final ShelfTransferService? transfer;

  /// Completed reading sessions and the history queries over them.
  ///
  /// `null` on a backend without session storage yet (the dormant Supabase
  /// mode). Every session operation then fails cleanly with [lastError]
  /// instead of throwing or pretending to have saved something.
  final ReadingSessionRepository? sessionRepository;

  /// The readable clock. Injectable so session timestamps — and therefore the
  /// whole history — are deterministic under test. Always read UTC off this.
  final DateTime Function() _nowFn;

  /// Cached mirror of the repository contents for synchronous reads.
  List<ShelfBook> _library = const [];

  /// Reader identity, resolved once at startup.
  final UserProfile profile;

  /// Annual reading goal, edited from Settings and shown on Profile.
  /// A plain primitive: the product has no richer goal concept yet.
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

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  AppAppearance _appearance = AppAppearance.light;

  AppAppearance get appearance => _appearance;

  set appearance(AppAppearance value) {
    if (_appearance == value) return;
    _appearance = value;
    final repo = settingsRepository;
    if (repo != null) {
      unawaited(repo.setAppearance(value.name));
    }
    _notify();
  }

  /// Loads the initial shelf snapshot. Called once by the composition root
  /// before the first frame; safe to retry after a failure.
  Future<void> init() async {
    try {
      _library = await shelfRepository.getShelf();
      if (settingsRepository != null) {
        final settings = await settingsRepository!.getSettings();
        readingGoal = settings.readingGoal;
        if (settings.appearance case 'light' || 'dark' || 'dynamic') {
          _appearance = AppAppearance.values.byName(settings.appearance);
        }
      }
      _initialized = true;
      _initError = null;
    } catch (e) {
      _initError = e;
    }
    _notify();
  }

  /// Re-reads the repository cache after a wholesale change (import).
  Future<void> reloadFromStorage() async {
    try {
      _library = await shelfRepository.getShelf();
      if (settingsRepository != null) {
        final settings = await settingsRepository!.getSettings();
        readingGoal = settings.readingGoal;
        if (settings.appearance case 'light' || 'dark' || 'dynamic') {
          _appearance = AppAppearance.values.byName(settings.appearance);
        }
      }
    } catch (e) {
      _lastError = e;
    }
    _notify();
  }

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

  /// Real genre counts across the library, highest first. Used by Analytics so
  /// it never has to invent numbers.
  Map<String, int> genreCounts() {
    final counts = <String, int>{};
    for (final entry in _library) {
      for (final genre in entry.genres) {
        counts[genre] = (counts[genre] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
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
        id: _nextSessionId(active, endedAt),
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
    _activeSession = null;
    _notify();
    return true;
  }

  /// A completed session's primary key.
  ///
  /// Derived from the book plus the start/end instants, so re-running the same
  /// sequence of actions reproduces the same id. The trailing counter keeps
  /// ids unique even when an injected clock returns identical start *and* end
  /// instants twice — a collision would otherwise fail the primary key and
  /// throw away the reader's session.
  String _nextSessionId(ActiveReadingSession active, DateTime endedAt) =>
      '${active.bookId}::session::'
      '${active.startedAt.microsecondsSinceEpoch}::'
      '${endedAt.microsecondsSinceEpoch}::'
      '${_sessionSequence++}';

  int _sessionSequence = 0;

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
  /// Its recorded sessions go with it: `reading_sessions.book_id` cascades on
  /// delete, so history can never outlive the book it describes. Any session
  /// that was open for this book is dropped too — there would be nothing left
  /// to record it against.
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

  /// Sets the annual reading goal. Values below 1 are rejected.
  void setReadingGoal(int goal) {
    if (goal < 1 || goal == readingGoal) return;
    readingGoal = goal;
    final repo = settingsRepository;
    if (repo != null) {
      unawaited(repo.setReadingGoal(goal));
    }
    _notify();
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
