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
import '../../domain/repositories/book_search_key.dart';
import '../../domain/repositories/profile_repository.dart';
import '../../domain/repositories/reading_goal_repository.dart';
import '../../domain/repositories/reading_session_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/shelf_repository.dart';
import '../../domain/services/reading_analytics_builder.dart';
import 'active_reading_session.dart';
import 'book_content.dart';
import 'book_content_coordinator.dart';
import 'goal_coordinator.dart';
import 'session_coordinator.dart';
import 'shelf_coordinator_host.dart';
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
class ShelfState extends ChangeNotifier implements ShelfStateHost {
  ShelfState({
    required this.shelfRepository,
    required this.bookRepository,
    required this.profile,
    this.readingGoal = 12,
    this.profileRepository,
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

  /// Avoids repeatedly asking the catalogue to repair the same legacy cover
  /// URL while a placeholder is displayed (including across rebuilt widgets).
  final Set<String> _coverRefreshesAttempted = <String>{};

  /// Durable reader identity, when the backend owns it.
  ///
  /// Optional because a backend may hand [profile] in as a snapshot without
  /// offering to write it back. `null` disables the profile editor rather than
  /// letting it appear to save and silently do nothing.
  final ProfileRepository? profileRepository;

  /// Durable preferences, when the current backend persists them. May be
  /// `null` (mock mode): the state then keeps its in-memory defaults.
  final SettingsRepository? settingsRepository;

  /// The export/import service, when the backend supports transferable
  /// backups (local mode). `null` in cloud modes, which is why the
  /// Settings data section can disable itself cleanly.
  final ShelfTransferService? transfer;

  /// Completed reading sessions and the history queries over them.
  ///
  /// `null` only for states constructed without session storage, such as
  /// focused tests. The shipped local runtime always provides it.
  @override
  final ReadingSessionRepository? sessionRepository;

  /// Reading goals. Always provided together with the per-book content
  /// repositories; `null` on a backend that stores none of them.
  @override
  final ReadingGoalRepository? goalRepository;

  final BookNoteRepository? noteRepository;
  final BookmarkRepository? bookmarkRepository;
  final BookQuoteRepository? quoteRepository;
  final BookReviewRepository? reviewRepository;

  /// The readable clock. Injectable so session timestamps — and therefore the
  /// whole history — are deterministic under test. Always read UTC off this.
  final DateTime Function() _nowFn;

  final ShelfIdGenerator _ids;

  /// Extracted coordinators. [ShelfState] remains the only type widgets talk
  /// to; these own their section's logic and call back through the
  /// [ShelfStateHost] interface above for the failure slots, the notify hook,
  /// the id generator, the clock and shelf membership.
  late final SessionCoordinator _sessions = SessionCoordinator(this);
  late final GoalCoordinator _goals = GoalCoordinator(this);
  late final BookContentCoordinator _content = BookContentCoordinator(this);

  @override
  void reject(ShelfValidationError error) => _reject(error);

  @override
  void fail(Object error) {
    _lastError = error;
    _lastValidationError = null;
  }

  @override
  void clearFailure() => _clearFailure();

  @override
  void notify() => _notify();

  @override
  ShelfIdGenerator get ids => _ids;

  @override
  DateTime nowUtc() => _nowFn().toUtc();

  @override
  bool containsBook(String bookId) => contains(bookId);

  @override
  ContentRepositorySet? get contentRepositories {
    final notes = noteRepository;
    final bookmarks = bookmarkRepository;
    final quotes = quoteRepository;
    final reviews = reviewRepository;
    if (notes == null ||
        bookmarks == null ||
        quotes == null ||
        reviews == null) {
      return null;
    }
    return (
      notes: notes,
      bookmarks: bookmarks,
      quotes: quotes,
      reviews: reviews,
    );
  }

  /// Cached mirror of the repository contents for synchronous reads.
  List<ShelfBook> _library = const [];

  /// Reader identity. Re-read from the backend after a rename and after an
  /// import, both of which replace the stored row.
  ///
  /// Mutable like [readingGoal] for the same reason: the backend is the source
  /// of truth and this mirrors it. Write it through [saveProfile], which
  /// validates and persists.
  UserProfile profile;

  /// True when the reader can genuinely rename themselves, because the backend
  /// can store the result. Controls whether the Profile screen offers the
  /// editor at all.
  bool get profileEditable => profileRepository != null;

  /// Persists a new display name (and optionally avatar) for the reader.
  ///
  /// Validated before writing: a blank name is refused with
  /// [ShelfValidationError.emptyProfileName] rather than stored. On success the
  /// in-memory [profile] is updated so the header reflects the new name
  /// immediately; on failure nothing changes.
  Future<bool> saveProfile({String? name, String? avatarUrl}) async {
    final repo = profileRepository;
    if (repo == null) {
      _reject(ShelfValidationError.profileNotEditable);
      return false;
    }
    final trimmed = name?.trim();
    if (trimmed != null && trimmed.isEmpty) {
      _reject(ShelfValidationError.emptyProfileName);
      return false;
    }
    final avatar = avatarUrl?.trim();
    if (avatar != null &&
        avatar.isNotEmpty &&
        !_isHttpUrl(avatar) &&
        !isLocalAvatarUri(avatar)) {
      // Caught here rather than at paint time: a bad address otherwise shows up
      // as a silently missing avatar with no explanation.
      _reject(ShelfValidationError.invalidAvatarUrl);
      return false;
    }
    final updated = profile.copyWith(name: trimmed, avatarUrl: avatar);
    _clearFailure();
    if (updated == profile) return true;
    try {
      await repo.saveProfile(updated);
    } catch (e) {
      _lastError = e;
      _notify();
      return false;
    }
    // Re-read rather than trusting the local copy: the backend is the source of
    // truth for identity, and it may normalize a value.
    //
    // The write already succeeded, so if this re-read fails the honest outcome
    // is "saved, but I could not confirm it" — not `true` with a header still
    // showing the old name. Reporting success there would tell the reader their
    // rename landed and then leave them looking at the previous one.
    UserProfile? confirmed;
    Object? readError;
    try {
      confirmed = await repo.getProfile();
    } catch (e) {
      readError = e;
    }
    profile = confirmed ?? updated;
    if (readError != null) _lastError = readError;
    _notify();
    return readError == null;
  }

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
      // An import replaces the stored profile row, so the identity held in
      // memory is now stale and would show the previous reader's name.
      final repo = profileRepository;
      if (repo != null) profile = await repo.getProfile();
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
    _personalQuoteAuthor = settings.personalQuoteAuthor;
    _quoteCardShowMark = settings.quoteCardShowMark;
    _personalQuoteAuthors = Map.of(settings.personalQuoteAuthors);
    _googleBooksApiKey = settings.googleBooksApiKey;
    _dailyGoalMinutes = settings.dailyGoalMinutes;
    final search = bookRepository;
    if (search is ApiKeyConfigurable) {
      (search as ApiKeyConfigurable).userApiKey = _googleBooksApiKey;
    }
  }

  // ------------------------------------------------------- daily goal

  int _dailyGoalMinutes = AppSettings.defaultDailyGoalMinutes;

  int get dailyGoalMinutes => _dailyGoalMinutes;

  static const int maxDailyGoalMinutes = 600;

  /// Saves the daily reading goal. Values outside 1–[maxDailyGoalMinutes] are
  /// rejected.
  Future<bool> setDailyGoalMinutes(int minutes) async {
    if (minutes < 1 || minutes > maxDailyGoalMinutes) return false;
    try {
      await settingsRepository?.setDailyGoalMinutes(minutes);
    } catch (e) {
      _lastError = e;
      return false;
    }
    _dailyGoalMinutes = minutes;
    _notify();
    return true;
  }

  // ------------------------------------------------------- book search key

  String _googleBooksApiKey = '';

  /// The reader's own Google Books API key; empty if none.
  String get googleBooksApiKey => _googleBooksApiKey;

  /// Whether the book provider takes a key and it can be remembered.
  bool get apiKeySupported =>
      bookRepository is ApiKeyConfigurable && settingsRepository != null;

  /// Tries [key] against the provider without saving it.
  Future<ApiKeyCheck> checkGoogleBooksApiKey(String key) async {
    final search = bookRepository;
    if (search is! ApiKeyConfigurable) return ApiKeyCheck.unreachable;
    try {
      return await (search as ApiKeyConfigurable).validateApiKey(key);
    } catch (e) {
      _lastError = e;
      return ApiKeyCheck.unreachable;
    }
  }

  /// Saves the reader's key (trimmed; empty removes it) and uses it at once.
  Future<bool> setGoogleBooksApiKey(String key) async {
    final value = key.trim();
    try {
      await settingsRepository?.setGoogleBooksApiKey(value);
    } catch (e) {
      _lastError = e;
      return false;
    }
    _googleBooksApiKey = value;
    final search = bookRepository;
    if (search is ApiKeyConfigurable) {
      (search as ApiKeyConfigurable).userApiKey = value;
    }
    _notify();
    return true;
  }

  Map<String, String> _personalQuoteAuthors = {};

  /// The name signing the personal quote [quoteId]: its own, if one was set
  /// for it, otherwise the default [personalQuoteAuthor]. Empty if neither.
  String authorForPersonalQuote(String quoteId) =>
      _personalQuoteAuthors[quoteId] ?? _personalQuoteAuthor;

  /// Whether [quoteId] has a name of its own rather than the default.
  bool hasOwnPersonalQuoteAuthor(String quoteId) =>
      _personalQuoteAuthors.containsKey(quoteId);

  /// Sets the author of one personal quote (trimmed, at most
  /// [personalQuoteAuthorMaxLength] characters). Empty returns it to the
  /// default name.
  Future<bool> setPersonalQuoteAuthorFor(String quoteId, String author) async {
    var value = author.trim();
    if (value.length > personalQuoteAuthorMaxLength) {
      value = value.substring(0, personalQuoteAuthorMaxLength).trimRight();
    }
    try {
      await settingsRepository?.setPersonalQuoteAuthorFor(quoteId, value);
    } catch (e) {
      _lastError = e;
      return false;
    }
    if (value.isEmpty) {
      _personalQuoteAuthors.remove(quoteId);
    } else {
      _personalQuoteAuthors[quoteId] = value;
    }
    _notify();
    return true;
  }

  String _personalQuoteAuthor = '';
  bool _quoteCardShowMark = true;

  /// The one name put on every share card of the reader's own quotes. Empty
  /// until they choose one.
  String get personalQuoteAuthor => _personalQuoteAuthor;

  /// Whether quote share cards carry the Shelf mark. Remembered.
  bool get quoteCardShowMark => _quoteCardShowMark;

  /// The longest author name a card will set.
  static const int personalQuoteAuthorMaxLength = 40;

  /// Saves the author for personal quotes: trimmed, at most
  /// [personalQuoteAuthorMaxLength] characters; empty clears it.
  Future<bool> setPersonalQuoteAuthor(String author) async {
    var value = author.trim();
    if (value.length > personalQuoteAuthorMaxLength) {
      value = value.substring(0, personalQuoteAuthorMaxLength).trimRight();
    }
    try {
      await settingsRepository?.setPersonalQuoteAuthor(value);
    } catch (e) {
      _lastError = e;
      return false;
    }
    _personalQuoteAuthor = value;
    _notify();
    return true;
  }

  /// Saves whether share cards show the Shelf mark.
  Future<bool> setQuoteCardShowMark(bool show) async {
    try {
      await settingsRepository?.setQuoteCardShowMark(show);
    } catch (e) {
      _lastError = e;
      return false;
    }
    _quoteCardShowMark = show;
    _notify();
    return true;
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
  /// Runs a shelf mutation and reloads the cache.
  ///
  /// [onRefused] names the reason a `false` result means, so a refusal is never
  /// silent: without it, "this book is already on your shelf" and "the database
  /// rejected the write" both looked like a button that quietly did nothing.
  Future<bool> _mutate(
    Future<bool> Function() operation, {
    required ShelfValidationError onRefused,
  }) async {
    _lastError = null;
    _lastValidationError = null;
    bool applied;
    try {
      applied = await operation();
    } catch (e) {
      _lastError = e;
      return false;
    }
    if (!applied) {
      _reject(onRefused);
      return false;
    }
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

  /// Repairs a legacy Google Books image URL that now serves its placeholder.
  /// Only the cover URL is persisted; a failed catalogue request leaves the
  /// reader's existing book and progress untouched.
  Future<bool> refreshStaleBookCover(String bookId) async {
    final entry = bookById(bookId);
    if (entry == null || !_isStaleGoogleCover(entry.book)) return false;
    if (!_coverRefreshesAttempted.add(bookId)) return false;

    try {
      final refreshed = await bookRepository.getBook(bookId);
      final coverUrl = refreshed?.coverUrl;
      if (coverUrl == null || coverUrl.isEmpty) return false;
      final uri = Uri.tryParse(coverUrl);
      if (uri == null ||
          uri.scheme != 'https' ||
          coverUrl == entry.book.coverUrl ||
          !uri.queryParameters.containsKey('imgtk')) {
        return false;
      }
      final changed = await shelfRepository.updateBookCover(bookId, coverUrl);
      if (changed) await _reload();
      return changed;
    } catch (_) {
      // Cover repair is best-effort. The existing placeholder fallback stays
      // available when the device is offline or the catalogue is unavailable.
      return false;
    }
  }

  bool _isStaleGoogleCover(Book book) {
    final uri = Uri.tryParse(book.coverUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'books.google.com' &&
        uri.path == '/books/content' &&
        uri.queryParameters['id'] == book.id &&
        uri.queryParameters['source'] == 'gbs_api' &&
        (!uri.queryParameters.containsKey('imgtk') ||
            uri.queryParameters['zoom'] == '2');
  }

  /// Catalogue search, delegated to the book repository.
  Future<List<Book>> searchBooks(String query) =>
      bookRepository.searchBooks(query);

  /// Whole catalogue, e.g. for the search sheet's initial list.
  Future<List<Book>> getCatalogue() => bookRepository.getCatalogue();

  /// Total pages across every book the reader has progressed through.
  ///
  /// This is *shelf progress*, not reading activity — the pages a book is at.
  /// Real "pages read" comes from sessions (see [analytics]); conflating the
  /// two would make a book appear read before it was opened.
  int get totalPagesRead => _library.fold(0, (sum, b) => sum + b.currentPage);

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

  /// Whether this backend can record reading sessions at all.
  bool get sessionsSupported => sessionRepository != null;

  /// Whether this backend stores goals and per-book reader content.
  bool get libraryContentSupported => goalRepository != null;

  /// The one reading session currently open, or `null` when idle.
  ///
  /// In-memory only, by design: a session is persisted exactly once, when it
  /// ends. It survives ordinary state changes and navigation because the state
  /// object outlives them. Owned by [_sessions]; see
  /// [SessionCoordinator.activeSession].
  ActiveReadingSession? get activeSession => _sessions.activeSession;

  /// Whether [bookId] is the book currently being read in a session.
  bool isSessionActiveFor(String bookId) =>
      _sessions.isSessionActiveFor(bookId);

  /// Starts a reading session for [bookId]. See [SessionCoordinator.startReadingSession]
  /// for the contract; shelf membership and the WANT_TO_READ transition are
  /// the shelf's business, which is why they arrive as callbacks.
  Future<bool> startReadingSession(String bookId) =>
      _sessions.startReadingSession(
        bookId,
        findBook: bookById,
        onStartFromWantToRead: startReading,
      );

  /// Ends the open session, recording it as history exactly once.
  ///
  /// Returns `false` when nothing is open — not an error, there is nothing to
  /// report. See [SessionCoordinator.endReadingSession] for the full contract.
  Future<bool> endReadingSession() => _sessions.endReadingSession(
    currentPageOf: (id) => bookById(id)?.currentPage,
  );

  /// Every session ever recorded, oldest first. Empty when unsupported.
  ///
  /// Throws on a storage failure; see [SessionCoordinator.allSessions].
  ///
  /// One read per library revision. Home, Shelf, Analytics and Profile all
  /// ask for every session whenever the library changes, and SQLite answers
  /// on the UI isolate, so four identical reads were four stalls. Every
  /// session write notifies (bumping [revision]), which retires the cached
  /// read; a failed read is dropped at once so a retry really retries. The
  /// list is unmodifiable because it is shared between screens.
  Future<List<ReadingSession>> allSessions() {
    final cached = _sessionsRead;
    if (cached != null && _sessionsReadRevision == _revision) return cached;
    _sessionsReadRevision = _revision;
    final read = _readSessionsOnce();
    _sessionsRead = read;
    return read;
  }

  Future<List<ReadingSession>>? _sessionsRead;
  int _sessionsReadRevision = -1;

  Future<List<ReadingSession>> _readSessionsOnce() async {
    try {
      return List.unmodifiable(await _sessions.allSessions());
    } catch (_) {
      _sessionsRead = null;
      rethrow;
    }
  }

  // -------------------------------------------------- historical session CRUD

  /// Records a session the reader is entering retrospectively. See
  /// [SessionCoordinator.addSession] for the contract.
  Future<bool> addSession({
    required String bookId,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
  }) => _sessions.addSession(
    bookId: bookId,
    startTime: startTime,
    endTime: endTime,
    startPage: startPage,
    endPage: endPage,
    bookExists: contains(bookId),
    // Resolved here rather than in the UI: this is the shelf cache's job,
    // and it keeps the editor from having to be told the book's length.
    totalPages: bookById(bookId)?.totalPages,
  );

  /// Updates a persisted session's date, times and page range. The existing
  /// row is fetched here (a shelf-cache concern) and handed to the
  /// coordinator with the new values.
  Future<bool> updateSession({
    required String id,
    required DateTime startTime,
    required DateTime endTime,
    required int startPage,
    required int endPage,
  }) async {
    _clearFailure();
    final existing = await getSession(id);
    if (existing == null) {
      _reject(ShelfValidationError.sessionNotFound);
      return false;
    }
    return _sessions.updateSession(
      existing: existing,
      startTime: startTime,
      endTime: endTime,
      startPage: startPage,
      endPage: endPage,
      // Bounded against the same book as the original record, so an edit
      // cannot be used to push a session past the end of the book.
      totalPages: bookById(existing.bookId)?.totalPages,
    );
  }

  /// Deletes a persisted session; the caller confirms first. See
  /// [SessionCoordinator.deleteSession].
  Future<bool> deleteSession(String id) => _sessions.deleteSession(id);

  /// One session by id, or `null`.
  ///
  /// Kept on [ShelfState] rather than in the coordinator: [updateSession] and
  /// several read paths need it, and it is the one session query whose failure
  /// is answered with `null` instead of a throw, because "could not prove the
  /// row exists" and "the row does not exist" are reported identically here.
  Future<ReadingSession?> getSession(String id) => _sessions.getSession(id);

  // -------------------------------------------------------- reading history

  /// Every recorded session for [bookId], newest first. See
  /// [SessionCoordinator.bookHistory]. Throws on a storage failure.
  Future<List<ReadingSession>> bookHistory(String bookId) =>
      _sessions.bookHistory(bookId);

  /// Recent sessions across the whole library, newest first.
  Future<List<ReadingSession>> recentHistory({int limit = 50}) =>
      _sessions.recentHistory(limit: limit);

  /// Sessions started within `[from, to]` inclusive, newest first.
  Future<List<ReadingSession>> historyInRange(DateTime from, DateTime to) =>
      _sessions.historyInRange(from, to);

  /// Per-day activity for the local days in `[from, to]`, ascending. Throws on
  /// a storage failure so a broken database cannot render as "no reading".
  Future<List<DailyReadingActivity>> dailyActivity({
    required DateTime from,
    required DateTime to,
  }) => _sessions.dailyActivity(from: from, to: to);

  /// The whole history summary for one book, read on demand.
  Future<BookReadingHistory> bookStats(String bookId) =>
      _sessions.bookStats(bookId);

  /// Real totals over every session ever recorded, or `null` when unsupported
  /// or unreadable. See [SessionCoordinator.readingTotals].
  Future<SessionTotals?> readingTotals() => _sessions.readingTotals();

  // ---------------------------------------------------------------- analytics

  /// The analytics snapshot for [period].
  ///
  /// Loads the reader's full session history once and derives every read model
  /// from it, so switching period genuinely changes the numbers and the period
  /// selectors cannot disagree with each other.
  ///
  /// Throws when the session history cannot be read: an empty snapshot is a
  /// real, common state and looks completely different from a broken database,
  /// so the two must not collapse into one.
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

  /// Every stored goal, newest period first. Throws on a storage failure so a
  /// broken database cannot render as "No goals set yet".
  Future<List<ReadingGoal>> goals() => _goals.goals();

  /// Creates or replaces a goal. One per (type, period). See
  /// [GoalCoordinator.saveGoal].
  Future<bool> saveGoal({
    required ReadingGoalType type,
    required int target,
    int? year,
    int? month,
  }) => _goals.saveGoal(type: type, target: target, year: year, month: month);

  /// Deletes a goal by id.
  Future<bool> deleteGoal(String id) => _goals.deleteGoal(id);

  /// Real progress for every stored goal, against each goal's own stored
  /// period. See [GoalCoordinator.goalProgress] for the attribution rules.
  Future<List<GoalProgress>> goalProgress() async {
    final sessions = await allSessions();
    return _goals.goalProgress(
      sessions: sessions,
      finishedBookIds: {
        for (final entry in _library)
          if (entry.isFinished) entry.id,
      },
    );
  }

  // ---------------------------------------------------------- book content

  /// Everything the reader has recorded about one book. Throws on a storage
  /// failure — four "empty" sections would be four confident lies. See
  /// [BookContentCoordinator.bookContent].
  Future<BookContent> bookContent(String bookId) =>
      _content.bookContent(bookId);

  /// Every quote saved from a book, in one read. Empty when unsupported.
  ///
  /// Throws on a storage failure, like [bookContent]: an empty list here would
  /// tell the reader their quotes are gone. Use this rather than
  /// [bookContent] per book when only quotes are needed — that is four
  /// queries for every book on the shelf.
  Future<List<Quote>> allQuotes() async {
    final repo = quoteRepository;
    if (repo == null) return const [];
    try {
      return await repo.allQuotes();
    } catch (e) {
      _lastError = e;
      rethrow;
    }
  }

  /// The reader's own quotes, not tied to a book. See [allQuotes].
  Future<List<PersonalQuote>> allPersonalQuotes() async {
    final repo = quoteRepository;
    if (repo == null) return const [];
    try {
      return await repo.allPersonalQuotes();
    } catch (e) {
      _lastError = e;
      rethrow;
    }
  }

  /// Adds a note. Blank text and negative pages are rejected before storage.
  Future<bool> addNote({
    required String bookId,
    required String text,
    int? page,
  }) => _content.addNote(bookId: bookId, text: text, page: page);

  /// Edits an existing note.
  Future<bool> updateNote({
    required String id,
    required String text,
    int? page,
  }) => _content.updateNote(id: id, text: text, page: page);

  /// Deletes a note.
  Future<bool> deleteNote(String id) => _content.deleteNote(id);

  /// Adds a page bookmark, refusing a second bookmark on the same page.
  Future<bool> addBookmark({
    required String bookId,
    required int page,
    String? label,
  }) => _content.addBookmark(bookId: bookId, page: page, label: label);

  /// Deletes a bookmark.
  Future<bool> deleteBookmark(String id) => _content.deleteBookmark(id);

  /// Adds a saved quote. Never blank.
  Future<bool> addQuote({
    required String bookId,
    required String text,
    int? page,
  }) => _content.addQuote(bookId: bookId, text: text, page: page);

  /// Edits a saved quote.
  Future<bool> updateQuote({
    required String id,
    required String text,
    int? page,
  }) => _content.updateQuote(id: id, text: text, page: page);

  /// Deletes a quote.
  Future<bool> deleteQuote(String id) => _content.deleteQuote(id);

  /// Saves a personal quote, signed with [author] when one is given.
  Future<bool> addPersonalQuote({
    required String text,
    String author = '',
  }) async {
    final id = await _content.addPersonalQuote(text: text);
    if (id == null) return false;
    // The quote is saved either way; a name that fails to save can still be
    // set from the share sheet.
    if (author.trim().isNotEmpty) await setPersonalQuoteAuthorFor(id, author);
    return true;
  }

  Future<bool> updatePersonalQuote({
    required String id,
    required String text,
  }) => _content.updatePersonalQuote(id: id, text: text);

  /// Deletes a personal quote, and the author chosen for it with it.
  Future<bool> deletePersonalQuote(String id) async {
    final deleted = await _content.deletePersonalQuote(id);
    if (deleted && _personalQuoteAuthors.containsKey(id)) {
      await setPersonalQuoteAuthorFor(id, '');
    }
    return deleted;
  }

  Future<bool> setQuoteFavorite({
    required String id,
    required bool isFavorite,
  }) => _content.setQuoteFavorite(id: id, isFavorite: isFavorite);

  /// Creates or replaces the reader's rating and optional review for a book.
  Future<bool> setReview({
    required String bookId,
    required int rating,
    String? review,
  }) => _content.setReview(bookId: bookId, rating: rating, review: review);

  /// Removes the rating/review for a book.
  Future<bool> deleteReview(String bookId) => _content.deleteReview(bookId);

  // --------------------------------------------------------------- mutations

  /// Mints an opaque identity for a book created entirely on this device.
  /// Catalogue books retain their provider identity; locally created books
  /// must never depend on connectivity or a provider response.
  String newLocalBookId() => _ids.next('book');

  /// Adds [book] to the library as WANT_TO_READ.
  ///
  /// Returns `false` (and changes nothing) when the book is already shelved, so
  /// the shelf can never contain duplicates.
  Future<bool> addBook(Book book) async => _mutate(
    () => shelfRepository.addBook(book),
    onRefused: ShelfValidationError.alreadyOnShelf,
  );

  /// Saves the reader's acquisition details without replacing catalogue data.
  Future<bool> updateBookAcquisition({
    required String bookId,
    required String source,
    required double? price,
    required String currency,
    required DateTime? acquiredDate,
  }) async {
    final entry = bookById(bookId);
    if (entry == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (source.trim().isEmpty ||
        currency.trim().isEmpty ||
        (price != null && (!price.isFinite || price < 0))) {
      _reject(ShelfValidationError.invalidAcquisitionDetails);
      return false;
    }
    final current = entry.book;
    final sourceValue = source.trim();
    final currencyValue = currency.trim().toUpperCase();
    final dateValue = acquiredDate == null
        ? null
        : DateTime(acquiredDate.year, acquiredDate.month, acquiredDate.day);
    if (current.source == sourceValue &&
        current.price == price &&
        current.currency == currencyValue &&
        current.acquiredDate == dateValue) {
      _clearFailure();
      return true;
    }
    return _mutate(
      () => shelfRepository.updateBookAcquisition(
        bookId: bookId,
        source: sourceValue,
        price: price,
        currency: currencyValue,
        acquiredDate: dateValue,
      ),
      onRefused: ShelfValidationError.unknownBook,
    );
  }

  /// Files a shelved book under [genres], trimmed and without repeats.
  Future<bool> updateGenres(String bookId, List<String> genres) async {
    if (bookById(bookId) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    final seen = <String>{};
    final cleaned = [
      for (final genre in genres.map((g) => g.trim()))
        if (genre.isNotEmpty && seen.add(genre.toLowerCase())) genre,
    ];
    return _mutate(
      () => shelfRepository.updateGenres(bookId, cleaned),
      onRefused: ShelfValidationError.unknownBook,
    );
  }

  /// Saves a known positive page count and applies the page-range invariant.
  Future<bool> updateTotalPages(String bookId, int totalPages) async {
    final entry = bookById(bookId);
    if (entry == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (totalPages < 1) {
      _reject(ShelfValidationError.invalidBookLength);
      return false;
    }
    if (entry.totalPages == totalPages) {
      _clearFailure();
      return true;
    }
    return _mutate(
      () => shelfRepository.updateTotalPages(bookId, totalPages),
      onRefused: ShelfValidationError.unknownBook,
    );
  }

  /// Tries the catalogue once for a missing page count, then saves only a
  /// positive result. A failed lookup remains a missing value for the UI to
  /// ask the reader to enter.
  final Set<String> _pageCountRefreshesAttempted = <String>{};

  Future<int?> refreshPageCount(String bookId) async {
    final entry = bookById(bookId);
    if (entry == null) {
      _reject(ShelfValidationError.unknownBook);
      return null;
    }
    final existing = entry.totalPages;
    if (existing != null && existing > 0) return existing;
    if (!_pageCountRefreshesAttempted.add(bookId)) return null;

    try {
      final result = await bookRepository.getBook(bookId);
      final pageCount = result?.totalPages;
      if (pageCount == null || pageCount < 1) return null;
      if (!await updateTotalPages(bookId, pageCount)) return null;
      return bookById(bookId)?.totalPages;
    } catch (error) {
      _lastError = error;
      return null;
    }
  }

  /// WANT_TO_READ -> READING.
  ///
  /// Returns `false` if the book is missing or not waiting to be read.
  Future<bool> startReading(String id) async {
    final entry = bookById(id);
    if (entry == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (entry.status != ReadingStatus.wantToRead) {
      _reject(ShelfValidationError.invalidStatusTransition);
      return false;
    }
    return _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.reading),
      onRefused: ShelfValidationError.invalidStatusTransition,
    );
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
    if (entry == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (entry.status != ReadingStatus.reading) {
      _reject(ShelfValidationError.invalidStatusTransition);
      return false;
    }

    // Captured before the transition: finishing snaps progress to the full page
    // count, but a book with an unknown page count resets to page 0 — and a
    // session should still report the pages the reader genuinely got through.
    final sessionWasOpen = isSessionActiveFor(id);
    final pageAtFinish = entry.currentPage;

    final applied = await _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.finished),
      onRefused: ShelfValidationError.invalidStatusTransition,
    );
    if (!applied) return false;

    if (sessionWasOpen) {
      await _sessions.endReadingSession(
        currentPageOf: (bookId) => bookById(bookId)?.currentPage,
        endPageOverride: pageAtFinish,
      );
    }
    return true;
  }

  /// Marks any unfinished book as completed. One that was never started goes
  /// through READING first, so the status rules still hold.
  Future<bool> markFinished(String id) async {
    if (bookById(id)?.isWantToRead ?? false) {
      if (!await startReading(id)) return false;
    }
    return finish(id);
  }

  /// Moves a book back to WANT_TO_READ. Kept out of the primary flow but needed
  /// so a mis-added book is not permanently stuck in the shelf.
  ///
  /// An open session for this book is closed first, at the page reached so far,
  /// so resetting progress cannot silently swallow a run already in progress.
  Future<bool> moveToWantToRead(String id) async {
    final entry = bookById(id);
    if (entry == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (entry.status == ReadingStatus.wantToRead) {
      _reject(ShelfValidationError.invalidStatusTransition);
      return false;
    }
    if (isSessionActiveFor(id)) {
      await endReadingSession();
    }
    return _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.wantToRead),
      onRefused: ShelfValidationError.invalidStatusTransition,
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
    if (bookById(id) == null) {
      _reject(ShelfValidationError.unknownBook);
      return false;
    }
    return _mutate(
      () => shelfRepository.updateProgress(id, page),
      onRefused: ShelfValidationError.unknownBook,
    );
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
    final removed = await _mutate(
      () => shelfRepository.removeBook(id),
      onRefused: ShelfValidationError.unknownBook,
    );
    if (removed && isSessionActiveFor(id)) {
      _sessions.dropActiveSession(notify: true);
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

  /// True when [value] is an absolute `http`/`https` URL.
  ///
  /// Deliberately narrow: `NetworkImage` will not fetch anything else, so
  /// rejecting the rest here turns a mystery broken avatar into a clear message.
  /// Whether [value] is a photo the reader picked, as saved by the avatar
  /// store: a `file:` URI to `…/avatar/avatar-<n>.png` in the app's own
  /// storage. Anything else under `file:` is refused, so a profile can never
  /// point at an arbitrary file on the device.
  static bool isLocalAvatarUri(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'file') return false;
    final segments = uri.pathSegments;
    return segments.length >= 2 &&
        segments[segments.length - 2] == 'avatar' &&
        RegExp(r'^avatar-\d+\.png$').hasMatch(segments.last) &&
        !segments.contains('..');
  }

  static bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.isAbsolute &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  /// A plain-language description of a repository failure.
  ///
  /// Raw driver messages ("UNIQUE constraint failed: bookmarks.book_id,
  /// bookmarks.page") are never shown to a reader: they leak schema names and
  /// read as a crash. The underlying error is still preserved on [lastError] for
  /// logging.
  static String _friendlyError(Object error) {
    // A String in `lastError` was written by this class, for a reader, on
    // purpose — e.g. which book still holds the open session. Translating it
    // here replaced three specific, useful messages with "Something went
    // wrong. Please try again.", which told the reader nothing they could act
    // on. The contract is: messages *written by this codebase* pass through,
    // and only foreign text (driver, driver-adjacent, developer diagnostics)
    // gets translated.
    if (error is String) return error;
    if (error is ShelfImportException) return error.message;
    // The domain constructors and local repositories spell their rejections as
    // `ArgumentError` with a plain-language message ("Profile name must be
    // non-empty.", "Rating must be between 1 and 5."). Dropping to the generic
    // fallback replaced exactly the specific reason the reader could act on —
    // the same swallowing the String pass-through above exists to prevent.
    // Only the message is read: `toString()` also appends the offending
    // *value*, which can be any string the reader typed.
    if (error is ArgumentError) {
      final message = error.message;
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
      // No message (e.g. `ArgumentError.value(x, 'name')`): the message slot
      // carries no copy, so fall through to the translation below rather than
      // rendering a bare "Invalid argument".
    }
    // Reader-facing by construction: its [DuplicateBookmarkException.message]
    // is a full sentence about the reader's own bookmark. Its `toString()` is
    // `DuplicateBookmarkException(b1, page 5)` — an identifier-shaped string
    // the translation below would not match anyway.
    if (error is DuplicateBookmarkException) return error.message;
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
