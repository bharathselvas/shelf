import 'book.dart';
import 'shelf_book.dart';
import 'user_profile.dart';

/// Data transfer result types shared between the transfer service and the
/// application state, so features never need to import the data layer.

/// One validated, normalized import payload — the preview boundary.
///
/// Built only by [ShelfTransferService.parseImport]; the UI shows the counts
/// from it before any write happens (the confirmation boundary).
class ShelfImportData {
  const ShelfImportData({
    required this.profile,
    required this.books,
    required this.shelf,
    required this.readingGoal,
    required this.appearance,
    required this.exportedAt,
  });

  final UserProfile profile;
  final List<Book> books;
  final List<ShelfBook> shelf;
  final int readingGoal;
  final String appearance;
  final DateTime exportedAt;

  int get bookCount => books.length;
  int get shelfEntryCount => shelf.length;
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

