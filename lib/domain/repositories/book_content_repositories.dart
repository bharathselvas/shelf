import '../models/book_extras.dart';

/// Persisted book notes.
///
/// A note belongs to a book and cascades away with it: there is no reading
/// activity that outlives the book it describes.
abstract class BookNoteRepository {
  /// Every note for [bookId], newest first (updated_at DESC, id DESC).
  Future<List<Note>> notesForBook(String bookId);

  /// One note by id, or `null`.
  Future<Note?> getNote(String id);

  /// Inserts a note. Throws when the id is already taken.
  Future<void> addNote(Note note);

  /// Replaces the mutable fields of an existing note. `false` when unknown.
  Future<bool> updateNote(Note note);

  /// Deletes a note. `false` when unknown.
  Future<bool> deleteNote(String id);

  /// Every note across the library, newest first.
  Future<List<Note>> allNotes();
}

/// Persisted page bookmarks.
///
/// A book cannot hold two bookmarks for the same page: [addBookmark] rejects a
/// duplicate slot rather than silently creating one, because a second bookmark
/// at page 41 is never what the reader meant.
abstract class BookmarkRepository {
  Future<List<Bookmark>> bookmarksForBook(String bookId);

  Future<Bookmark?> getBookmark(String id);

  /// Inserts a bookmark.
  ///
  /// Throws a [DuplicateBookmarkException] when `bookId` + `page` is already
  /// bookmarked.
  Future<void> addBookmark(Bookmark bookmark);

  Future<bool> deleteBookmark(String id);

  /// The bookmark at [page] for [bookId], or `null`.
  Future<Bookmark?> bookmarkAt(String bookId, int page);

  Future<List<Bookmark>> allBookmarks();
}

/// Persisted saved quotes.
abstract class BookQuoteRepository {
  Future<List<Quote>> quotesForBook(String bookId);

  Future<Quote?> getQuote(String id);

  Future<void> addQuote(Quote quote);

  Future<bool> updateQuote(Quote quote);

  Future<bool> deleteQuote(String id);

  Future<List<Quote>> allQuotes();

  Future<List<PersonalQuote>> allPersonalQuotes();

  Future<PersonalQuote?> getPersonalQuote(String id);

  Future<void> addPersonalQuote(PersonalQuote quote);

  Future<bool> updatePersonalQuote(PersonalQuote quote);

  Future<bool> deletePersonalQuote(String id);

  Future<bool> setFavorite({required String id, required bool isFavorite});
}

/// The reader's own rating and review, at most one per book.
abstract class BookReviewRepository {
  /// The review for [bookId], or `null` when the book is unrated.
  Future<Review?> reviewForBook(String bookId);

  /// Inserts or replaces the review for its book.
  Future<void> setReview(Review review);

  /// Removes the review for [bookId]. `false` when there was none.
  Future<bool> deleteReview(String bookId);

  /// Every review, newest first.
  Future<List<Review>> allReviews();
}

/// Raised when a bookmark would duplicate an existing book/page slot.
class DuplicateBookmarkException implements Exception {
  const DuplicateBookmarkException(this.bookId, this.page);

  final String bookId;
  final int page;

  String get message => 'Page $page is already bookmarked for this book.';

  @override
  String toString() => 'DuplicateBookmarkException($bookId, page $page)';
}
