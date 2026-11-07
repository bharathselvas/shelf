import '../../domain/repositories/book_content_repositories.dart';
import '../../domain/repositories/reading_goal_repository.dart';
import '../../domain/repositories/reading_session_repository.dart';
import 'shelf_id_generator.dart';
import 'shelf_validation.dart';

/// The per-book reader-content repositories, always supplied as a set.
typedef ContentRepositorySet = ({
  BookNoteRepository notes,
  BookmarkRepository bookmarks,
  BookQuoteRepository quotes,
  BookReviewRepository reviews,
});

/// Coordinators call back into their owning [ShelfState] for the pieces whose
/// truth lives outside them (the failure slot, the notify hook, the id
/// generator, the clock and shelf membership).
///
/// Restricting the surface to this interface is the point of the extraction:
/// a coordinator is compiled against exactly what it needs instead of the
/// whole 1,700-line state object.
abstract interface class ShelfStateHost {
  /// Names the reason a `false` result means, so a refusal is never silent.
  void reject(ShelfValidationError error);

  /// Records an unexpected repository failure. Clears any typed reason: a
  /// crash and a validation refusal are different claims and the latest wins.
  void fail(Object error);

  /// Clears both failure slots before a build-succeeds return.
  void clearFailure();

  /// Notifies listeners (and bumps the revision) on a completed mutation.
  void notify();

  /// Ids for reader-created rows.
  ShelfIdGenerator get ids;

  /// The injectable clock. Always read UTC off the value.
  DateTime nowUtc();

  /// Whether [bookId] is on the shelf.
  bool containsBook(String bookId);

  /// The per-book reader-content repositories, or `null` when this backend
  /// stores none of them (the coordinator then answers "empty content").
  ContentRepositorySet? get contentRepositories;

  /// The reading-goal repository, or `null` when unsupported.
  ReadingGoalRepository? get goalRepository;

  /// Completed reading sessions and the history queries over them, or `null`
  /// when this backend stores no session history.
  ReadingSessionRepository? get sessionRepository;
}
