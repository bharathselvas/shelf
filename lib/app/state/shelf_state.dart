import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models/book.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/models/user_profile.dart';
import '../../domain/repositories/book_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/shelf_repository.dart';
import '../../data/transfer/shelf_transfer_service.dart';
import '../../domain/models/shelf_import.dart';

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
/// books come from [BookRepository] and the library from [ShelfRepository]
/// (identity arrives as a [UserProfile] snapshot at composition time).
/// Transition *legality* (e.g. only READING books finish) is enforced here;
/// the repository only persists what it is given.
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
  });

  final ShelfRepository shelfRepository;
  final BookRepository bookRepository;

  /// Durable preferences, when the current backend persists them. May be
  /// `null` (mock mode): the state then keeps its in-memory defaults.
  final SettingsRepository? settingsRepository;

  /// The export/import service, when the backend supports transferable
  /// backups (local mode). `null` in mock or cloud modes, which is why the
  /// Settings data section can disable itself cleanly.
  final ShelfTransferService? transfer;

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
  /// Returns `false` if the book is missing or was not being read.
  Future<bool> finish(String id) async {
    final entry = bookById(id);
    if (entry == null || entry.status != ReadingStatus.reading) return false;
    return _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.finished),
    );
  }

  /// Moves a book back to WANT_TO_READ. Kept out of the primary flow but needed
  /// so a mis-added book is not permanently stuck in the shelf.
  Future<bool> moveToWantToRead(String id) async {
    final entry = bookById(id);
    if (entry == null || entry.status == ReadingStatus.wantToRead) {
      return false;
    }
    return _mutate(
      () => shelfRepository.updateStatus(id, ReadingStatus.wantToRead),
    );
  }

  /// Sets the current page, clamped to `0..totalPages`.
  ///
  /// Returns `false` when the book is not on the shelf.
  Future<bool> updatePage(String id, int page) async {
    if (bookById(id) == null) return false;
    return _mutate(() => shelfRepository.updateProgress(id, page));
  }

  /// Removes a book from the library entirely.
  ///
  /// Returns `false` when the book is not on the shelf.
  Future<bool> removeBook(String id) async =>
      _mutate(() => shelfRepository.removeBook(id));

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
