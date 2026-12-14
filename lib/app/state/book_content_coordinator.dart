import '../../domain/models/book_extras.dart';
import '../../domain/repositories/book_content_repositories.dart';
import 'book_content.dart';
import 'shelf_coordinator_host.dart';
import 'shelf_validation.dart';

/// Notes, bookmarks, quotes and ratings, extracted from [ShelfState].
///
/// All four repositories arrive together or not at all — [ShelfState]'s
/// constructor enforces that, and this coordinator trusts it (the record type
/// is either `null` or complete). A backend without content support answers
/// an empty [BookContent] rather than throwing, because "this device does not
/// track notes" is honest while "could not read them" is a different claim.
class BookContentCoordinator {
  BookContentCoordinator(ShelfStateHost host) : _host = host;

  final ShelfStateHost _host;

  /// Everything the reader has recorded about one book.
  Future<BookContent> bookContent(String bookId) async {
    final repos = _host.contentRepositories;
    if (repos == null) return BookContent(bookId: bookId);
    try {
      return BookContent(
        bookId: bookId,
        notes: await repos.notes.notesForBook(bookId),
        bookmarks: await repos.bookmarks.bookmarksForBook(bookId),
        quotes: await repos.quotes.quotesForBook(bookId),
        review: await repos.reviews.reviewForBook(bookId),
      );
    } catch (e) {
      // An empty BookContent here would render as “No notes yet” and “Not
      // rated” across four sections — four confident claims about data that
      // was never read. Record the cause and rethrow so the screen can say it
      // could not load.
      _host.fail(e);
      Error.throwWithStackTrace(e, StackTrace.current);
    }
  }

  /// Adds a note. Blank text and negative pages are rejected before storage.
  Future<bool> addNote({
    required String bookId,
    required String text,
    int? page,
  }) async {
    final repo = _checkedRepo((r) => r.notes);
    if (repo == null) return false;
    if (!_host.containsBook(bookId)) {
      _host.reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (text.trim().isEmpty) {
      _host.reject(ShelfValidationError.emptyText);
      return false;
    }
    if (!_validPage(page)) return false;
    final now = _host.nowUtc();
    try {
      await repo.addNote(
        Note(
          id: _host.ids.next('note'),
          bookId: bookId,
          text: text,
          page: page,
          createdAt: now,
          updatedAt: now,
        ),
      );
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Edits an existing note.
  Future<bool> updateNote({
    required String id,
    required String text,
    int? page,
  }) async {
    final repo = _host.contentRepositories?.notes;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    if (text.trim().isEmpty) {
      _host.reject(ShelfValidationError.emptyText);
      return false;
    }
    if (!_validPage(page)) return false;
    final existing = await repo.getNote(id);
    if (existing == null) {
      _host.reject(ShelfValidationError.noteNotFound);
      return false;
    }
    try {
      await repo.updateNote(
        existing.copyWith(
          text: text,
          page: page,
          clearPage: page == null,
          updatedAt: _host.nowUtc(),
        ),
      );
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Deletes a note.
  Future<bool> deleteNote(String id) => deleteUsing(
    _host.contentRepositories?.notes.deleteNote,
    id,
    ShelfValidationError.noteNotFound,
  );

  /// Adds a page bookmark, refusing a second bookmark on the same page.
  Future<bool> addBookmark({
    required String bookId,
    required int page,
    String? label,
  }) async {
    final repos = _host.contentRepositories;
    if (repos == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    if (!_host.containsBook(bookId)) {
      _host.reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (page < 0) {
      _host.reject(ShelfValidationError.negativePage);
      return false;
    }
    if (await repos.bookmarks.bookmarkAt(bookId, page) != null) {
      _host.reject(ShelfValidationError.duplicateBookmark);
      return false;
    }
    try {
      await repos.bookmarks.addBookmark(
        Bookmark(
          id: _host.ids.next('bm'),
          bookId: bookId,
          page: page,
          label: label,
          createdAt: _host.nowUtc(),
        ),
      );
    } on DuplicateBookmarkException {
      _host.reject(ShelfValidationError.duplicateBookmark);
      return false;
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Deletes a bookmark.
  Future<bool> deleteBookmark(String id) => deleteUsing(
    _host.contentRepositories?.bookmarks.deleteBookmark,
    id,
    ShelfValidationError.bookmarkNotFound,
  );

  /// Adds a saved quote. Never blank.
  Future<bool> addQuote({
    required String bookId,
    required String text,
    int? page,
  }) async {
    final repo = _checkedRepo((r) => r.quotes);
    if (repo == null) return false;
    if (!_host.containsBook(bookId)) {
      _host.reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (text.trim().isEmpty) {
      _host.reject(ShelfValidationError.emptyText);
      return false;
    }
    if (!_validPage(page)) return false;
    final now = _host.nowUtc();
    try {
      await repo.addQuote(
        Quote(
          id: _host.ids.next('quote'),
          bookId: bookId,
          text: text,
          page: page,
          createdAt: now,
          updatedAt: now,
        ),
      );
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Edits a saved quote.
  Future<bool> updateQuote({
    required String id,
    required String text,
    int? page,
  }) async {
    final repo = _host.contentRepositories?.quotes;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    if (text.trim().isEmpty) {
      _host.reject(ShelfValidationError.emptyText);
      return false;
    }
    if (!_validPage(page)) return false;
    final existing = await repo.getQuote(id);
    if (existing == null) {
      _host.reject(ShelfValidationError.quoteNotFound);
      return false;
    }
    try {
      await repo.updateQuote(
        existing.copyWith(
          text: text,
          page: page,
          clearPage: page == null,
          updatedAt: _host.nowUtc(),
        ),
      );
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Deletes a quote.
  Future<bool> deleteQuote(String id) => deleteUsing(
    _host.contentRepositories?.quotes.deleteQuote,
    id,
    ShelfValidationError.quoteNotFound,
  );

  Future<String?> addPersonalQuote({required String text}) async {
    final repo = _checkedRepo((r) => r.quotes);
    if (repo == null) return null;
    if (text.trim().isEmpty) {
      _host.reject(ShelfValidationError.emptyText);
      return null;
    }
    final now = _host.nowUtc();
    final id = _host.ids.next('personal_quote');
    try {
      await repo.addPersonalQuote(
        PersonalQuote(id: id, text: text, createdAt: now, updatedAt: now),
      );
    } catch (e) {
      _host.fail(e);
      return null;
    }
    _host.clearFailure();
    _host.notify();
    return id;
  }

  Future<bool> updatePersonalQuote({
    required String id,
    required String text,
  }) async {
    final repo = _checkedRepo((r) => r.quotes);
    if (repo == null) return false;
    if (text.trim().isEmpty) {
      _host.reject(ShelfValidationError.emptyText);
      return false;
    }
    try {
      final existing = await repo.getPersonalQuote(id);
      if (existing == null) {
        _host.reject(ShelfValidationError.quoteNotFound);
        return false;
      }
      if (!await repo.updatePersonalQuote(
        existing.copyWith(text: text, updatedAt: _host.nowUtc()),
      )) {
        _host.reject(ShelfValidationError.quoteNotFound);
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

  Future<bool> deletePersonalQuote(String id) => deleteUsing(
    _host.contentRepositories?.quotes.deletePersonalQuote,
    id,
    ShelfValidationError.quoteNotFound,
  );

  Future<bool> setQuoteFavorite({
    required String id,
    required bool isFavorite,
  }) async {
    final repo = _checkedRepo((r) => r.quotes);
    if (repo == null) return false;
    try {
      if (!await repo.setFavorite(id: id, isFavorite: isFavorite)) {
        _host.reject(ShelfValidationError.quoteNotFound);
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

  /// Creates or replaces the reader's rating and optional review for a book.
  Future<bool> setReview({
    required String bookId,
    required int rating,
    String? review,
  }) async {
    final repo = _host.contentRepositories?.reviews;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    if (!_host.containsBook(bookId)) {
      _host.reject(ShelfValidationError.unknownBook);
      return false;
    }
    if (rating < 1 || rating > 5) {
      _host.reject(ShelfValidationError.invalidRating);
      return false;
    }
    final now = _host.nowUtc();
    final existing = await repo.reviewForBook(bookId);
    try {
      await repo.setReview(
        Review(
          bookId: bookId,
          rating: rating,
          review: review,
          // Preserve the original creation time when editing, so “rated on”
          // stays truthful.
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        ),
      );
    } catch (e) {
      _host.fail(e);
      return false;
    }
    _host.clearFailure();
    _host.notify();
    return true;
  }

  /// Removes the rating/review for a book.
  Future<bool> deleteReview(String bookId) async {
    final repo = _host.contentRepositories?.reviews;
    if (repo == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      if (!await repo.deleteReview(bookId)) {
        _host.reject(ShelfValidationError.reviewNotFound);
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

  /// Shared delete path for the four content kinds.
  Future<bool> deleteUsing(
    Future<bool> Function(String)? operation,
    String id,
    ShelfValidationError missing,
  ) async {
    if (operation == null) {
      _host.reject(ShelfValidationError.unsupported);
      return false;
    }
    try {
      if (!await operation(id)) {
        _host.reject(missing);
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

  /// The requested repository after the content-support precondition has
  /// passed. On a miss the failure is already reported and `null` is
  /// returned; the book-membership check stays at each call site because the
  /// update/delete paths do not carry a bookId.
  R? _checkedRepo<R>(R? Function(ContentRepositorySet) select) {
    final repos = _host.contentRepositories;
    if (repos == null) {
      _host.reject(ShelfValidationError.unsupported);
      return null;
    }
    return select(repos);
  }

  bool _validPage(int? page) {
    if (page != null && page < 0) {
      _host.reject(ShelfValidationError.negativePage);
      return false;
    }
    return true;
  }
}
