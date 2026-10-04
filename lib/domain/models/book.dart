/// Immutable catalogue metadata for a book.
///
/// This describes what a book IS — identity, authorship and extent — not how
/// it is rendered and not where it sits on anyone's shelf. Shelf state
/// (status, progress) lives in [ShelfBook].
///
/// Only fields the current product actually uses are modelled. Notably there
/// are no acquisition dates, ratings or session history: those arrive with
/// later phases.
class Book {
  final String id;
  final String title;
  final String author;
  final String coverUrl;
  final String? synopsis;
  final List<String> genres;
  final int totalPages;

  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    this.synopsis,
    required this.genres,
    required this.totalPages,
  });

  /// An independent copy, so mutating one holder never affects another.
  Book copy() => Book(
    id: id,
    title: title,
    author: author,
    coverUrl: coverUrl,
    synopsis: synopsis,
    genres: List<String>.of(genres),
    totalPages: totalPages,
  );
}
