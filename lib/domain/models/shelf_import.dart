import 'book.dart';
import 'book_extras.dart';
import 'reading_goal.dart';
import 'reading_session.dart';
import 'shelf_book.dart';
import 'user_profile.dart';

/// Data transfer result types shared between the transfer service and the
/// application state, so features never need to import the data layer.

/// One validated, normalized import payload — the preview boundary.
///
/// Built only by `ShelfTransferService.parseImport`; the UI shows the counts
/// from it before any write happens (the confirmation boundary).
class ShelfImportData {
  const ShelfImportData({
    required this.profile,
    required this.books,
    required this.shelf,
    required this.readingGoal,
    required this.appearance,
    required this.exportedAt,
    this.sessions = const [],
    this.goals = const [],
    this.notes = const [],
    this.bookmarks = const [],
    this.quotes = const [],
    this.personalQuotes = const [],
    this.reviews = const [],
  });

  /// The reader identity carried by the backup, or `null` when the file has
  /// none.
  ///
  /// Nullable because a database whose profile row was never materialized (or
  /// one cleared by an earlier import) exports `null` — and rejecting such a
  /// file would mean the app could write a backup it then refuses to read. A
  /// null profile means "leave the current identity alone", never "erase it".
  final UserProfile? profile;
  final List<Book> books;
  final List<ShelfBook> shelf;
  final int readingGoal;
  final String appearance;
  final DateTime exportedAt;

  /// Completed reading sessions.
  final List<ReadingSession> sessions;

  /// Reading goals.
  final List<ReadingGoal> goals;

  final List<Note> notes;
  final List<Bookmark> bookmarks;
  final List<Quote> quotes;
  final List<PersonalQuote> personalQuotes;
  final List<Review> reviews;

  int get bookCount => books.length;
  int get shelfEntryCount => shelf.length;
  int get sessionCount => sessions.length;
  int get goalCount => goals.length;
  int get noteCount => notes.length;
  int get bookmarkCount => bookmarks.length;
  int get quoteCount => quotes.length + personalQuotes.length;
  int get reviewCount => reviews.length;

  /// A one-line summary for the confirmation dialog, naming exactly what the
  /// reader is about to replace.
  String get summary =>
      '$bookCount books, $shelfEntryCount shelf entries, '
      '$sessionCount sessions, $goalCount goals, $noteCount notes, '
      '$bookmarkCount bookmarks, $quoteCount quotes, '
      '$reviewCount reviews';
}

/// A rejected import. [code] is stable for programmatic use; [message] is
/// user-safe (field names and structural reasons only — never file contents,
/// paths, or credentials).
class ShelfImportException implements Exception {
  const ShelfImportException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ShelfImportException($code): $message';
}
