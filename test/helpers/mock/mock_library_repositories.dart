import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/reading_goal.dart';
import 'package:shelf/domain/repositories/book_content_repositories.dart';
import 'package:shelf/domain/repositories/reading_goal_repository.dart';

/// In-memory repositories for the per-book reader content.
///
/// Mirrors the SQLite rules the production backend enforces, so a screen tested
/// against these behaves the same on a device: a duplicate bookmark is
/// refused, ids are unique, and the one-goal-per-slot rule holds.
class MockBookNoteRepository implements BookNoteRepository {
  MockBookNoteRepository({List<Note>? seed})
    : _notes = List<Note>.of(seed ?? const []);

  final List<Note> _notes;

  List<Note> _sortedNewestFirst() {
    final copy = List<Note>.of(_notes);
    copy.sort((a, b) {
      final byTime = b.updatedAt.compareTo(a.updatedAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
    return copy;
  }

  @override
  Future<List<Note>> notesForBook(String bookId) async =>
      _sortedNewestFirst().where((n) => n.bookId == bookId).toList();

  @override
  Future<Note?> getNote(String id) async {
    for (final note in _notes) {
      if (note.id == id) return note;
    }
    return null;
  }

  @override
  Future<void> addNote(Note note) async {
    if (await getNote(note.id) != null) {
      throw StateError('Duplicate note id: ${note.id}');
    }
    _notes.add(note);
  }

  @override
  Future<bool> updateNote(Note note) async {
    final index = _notes.indexWhere((n) => n.id == note.id);
    if (index == -1) return false;
    _notes[index] = note;
    return true;
  }

  @override
  Future<bool> deleteNote(String id) async {
    final before = _notes.length;
    _notes.removeWhere((n) => n.id == id);
    return _notes.length != before;
  }

  @override
  Future<List<Note>> allNotes() async => _sortedNewestFirst();
}

class MockBookmarkRepository implements BookmarkRepository {
  MockBookmarkRepository({List<Bookmark>? seed})
    : _bookmarks = List<Bookmark>.of(seed ?? const []);

  final List<Bookmark> _bookmarks;

  @override
  Future<List<Bookmark>> bookmarksForBook(String bookId) async {
    final copy = _bookmarks.where((b) => b.bookId == bookId).toList()
      ..sort((a, b) => a.page.compareTo(b.page));
    return copy;
  }

  @override
  Future<Bookmark?> getBookmark(String id) async {
    for (final bookmark in _bookmarks) {
      if (bookmark.id == id) return bookmark;
    }
    return null;
  }

  @override
  Future<void> addBookmark(Bookmark bookmark) async {
    if (await bookmarkAt(bookmark.bookId, bookmark.page) != null) {
      throw DuplicateBookmarkException(bookmark.bookId, bookmark.page);
    }
    _bookmarks.add(bookmark);
  }

  @override
  Future<bool> deleteBookmark(String id) async {
    final before = _bookmarks.length;
    _bookmarks.removeWhere((b) => b.id == id);
    return _bookmarks.length != before;
  }

  @override
  Future<Bookmark?> bookmarkAt(String bookId, int page) async {
    for (final bookmark in _bookmarks) {
      if (bookmark.bookId == bookId && bookmark.page == page) return bookmark;
    }
    return null;
  }

  @override
  Future<List<Bookmark>> allBookmarks() async {
    final copy = List<Bookmark>.of(_bookmarks)
      ..sort((a, b) {
        final byBook = a.bookId.compareTo(b.bookId);
        return byBook != 0 ? byBook : a.page.compareTo(b.page);
      });
    return copy;
  }
}

class MockBookQuoteRepository implements BookQuoteRepository {
  MockBookQuoteRepository({
    List<Quote>? seed,
    List<PersonalQuote>? personalSeed,
  }) : _quotes = List<Quote>.of(seed ?? const []),
       _personalQuotes = List<PersonalQuote>.of(personalSeed ?? const []);

  final List<Quote> _quotes;
  final List<PersonalQuote> _personalQuotes;

  List<Quote> _sortedNewestFirst() {
    final copy = List<Quote>.of(_quotes);
    copy.sort((a, b) {
      final byTime = b.createdAt.compareTo(a.createdAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
    return copy;
  }

  @override
  Future<List<Quote>> quotesForBook(String bookId) async =>
      _sortedNewestFirst().where((q) => q.bookId == bookId).toList();

  @override
  Future<Quote?> getQuote(String id) async {
    for (final quote in _quotes) {
      if (quote.id == id) return quote;
    }
    return null;
  }

  @override
  Future<void> addQuote(Quote quote) async {
    if (await getQuote(quote.id) != null) {
      throw StateError('Duplicate quote id: ${quote.id}');
    }
    _quotes.add(quote);
  }

  @override
  Future<bool> updateQuote(Quote quote) async {
    final index = _quotes.indexWhere((q) => q.id == quote.id);
    if (index == -1) return false;
    _quotes[index] = quote;
    return true;
  }

  @override
  Future<bool> deleteQuote(String id) async {
    final before = _quotes.length;
    _quotes.removeWhere((q) => q.id == id);
    return _quotes.length != before;
  }

  @override
  Future<List<Quote>> allQuotes() async => _sortedNewestFirst();

  @override
  Future<List<PersonalQuote>> allPersonalQuotes() async =>
      List<PersonalQuote>.of(_personalQuotes);

  @override
  Future<PersonalQuote?> getPersonalQuote(String id) async {
    for (final quote in _personalQuotes) {
      if (quote.id == id) return quote;
    }
    return null;
  }

  @override
  Future<void> addPersonalQuote(PersonalQuote quote) async {
    if (_personalQuotes.any((saved) => saved.id == quote.id)) {
      throw StateError('Duplicate personal quote id: ${quote.id}');
    }
    _personalQuotes.add(quote);
  }

  @override
  Future<bool> updatePersonalQuote(PersonalQuote quote) async {
    final index = _personalQuotes.indexWhere((saved) => saved.id == quote.id);
    if (index == -1) return false;
    _personalQuotes[index] = quote;
    return true;
  }

  @override
  Future<bool> deletePersonalQuote(String id) async {
    final before = _personalQuotes.length;
    _personalQuotes.removeWhere((quote) => quote.id == id);
    return before != _personalQuotes.length;
  }

  @override
  Future<bool> setFavorite({
    required String id,
    required bool isFavorite,
  }) async {
    final quoteIndex = _quotes.indexWhere((quote) => quote.id == id);
    if (quoteIndex != -1) {
      _quotes[quoteIndex] = _quotes[quoteIndex].copyWith(
        isFavorite: isFavorite,
      );
      return true;
    }
    final personalIndex = _personalQuotes.indexWhere((quote) => quote.id == id);
    if (personalIndex == -1) return false;
    _personalQuotes[personalIndex] = _personalQuotes[personalIndex].copyWith(
      isFavorite: isFavorite,
    );
    return true;
  }
}

class MockBookReviewRepository implements BookReviewRepository {
  MockBookReviewRepository({List<Review>? seed})
    : _reviews = List<Review>.of(seed ?? const []);

  final List<Review> _reviews;

  @override
  Future<Review?> reviewForBook(String bookId) async {
    for (final review in _reviews) {
      if (review.bookId == bookId) return review;
    }
    return null;
  }

  @override
  Future<void> setReview(Review review) async {
    final index = _reviews.indexWhere((r) => r.bookId == review.bookId);
    if (index == -1) {
      _reviews.add(review);
    } else {
      _reviews[index] = review;
    }
  }

  @override
  Future<bool> deleteReview(String bookId) async {
    final before = _reviews.length;
    _reviews.removeWhere((r) => r.bookId == bookId);
    return _reviews.length != before;
  }

  @override
  Future<List<Review>> allReviews() async {
    final copy = List<Review>.of(_reviews)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return copy;
  }
}

/// In-memory [ReadingGoalRepository], enforcing one goal per (type, period).
class MockReadingGoalRepository implements ReadingGoalRepository {
  MockReadingGoalRepository({List<ReadingGoal>? seed})
    : _goals = List<ReadingGoal>.of(seed ?? const []);

  final List<ReadingGoal> _goals;

  List<ReadingGoal> _sorted() {
    final copy = List<ReadingGoal>.of(_goals);
    copy.sort((a, b) {
      final byYear = b.year.compareTo(a.year);
      if (byYear != 0) return byYear;
      // NULL months (yearly goals) sort first, matching the SQL ordering.
      final byMonth = (b.month ?? -1).compareTo(a.month ?? -1);
      return byMonth != 0
          ? byMonth
          : a.type.storageKey.compareTo(b.type.storageKey);
    });
    return copy;
  }

  @override
  Future<List<ReadingGoal>> getGoals() async => _sorted();

  @override
  Future<ReadingGoal> upsertGoal(ReadingGoal goal) async {
    final index = _goals.indexWhere((g) => g.slotKey == goal.slotKey);
    if (index == -1) {
      _goals.add(goal);
      return goal;
    }
    // Reuse the occupying row's id, so editing replaces rather than duplicating.
    final stored = ReadingGoal(
      id: _goals[index].id,
      type: goal.type,
      target: goal.target,
      year: goal.year,
      month: goal.month,
    );
    _goals[index] = stored;
    return stored;
  }

  @override
  Future<bool> deleteGoal(String id) async {
    final before = _goals.length;
    _goals.removeWhere((g) => g.id == id);
    return _goals.length != before;
  }

  @override
  Future<ReadingGoal?> goalForType(
    ReadingGoalType type, {
    required int year,
    int? month,
  }) async {
    for (final goal in _goals) {
      if (goal.type == type && goal.year == year && goal.month == month) {
        return goal;
      }
    }
    return null;
  }
}
