/// Represents a book in the Shelf app.
/// OpenCode will later replace these with real Supabase + Google Books data.
class Book {
  final String id;
  final String title;
  final String author;
  final String coverUrl; // Will be replaced with Google Books cover URL
  final String? synopsis;
  final List<String> genres;
  final int totalPages;
  final int currentPage;
  final ReadingStatus status;
  final String? dateAdded;
  final String? dateFinished;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    this.synopsis,
    required this.genres,
    required this.totalPages,
    required this.currentPage,
    required this.status,
    this.dateAdded,
    this.dateFinished,
  });

  double get progressPercent =>
      totalPages > 0 ? currentPage / totalPages : 0.0;

  String get progressLabel =>
      '$currentPage of $totalPages pages (${(progressPercent * 100).toStringAsFixed(0)}%)';
}

enum ReadingStatus {
  reading,
  wantToRead,
  finished,
}

extension ReadingStatusLabel on ReadingStatus {
  String get label {
    switch (this) {
      case ReadingStatus.reading:
        return 'Reading';
      case ReadingStatus.wantToRead:
        return 'Want to Read';
      case ReadingStatus.finished:
        return 'Finished';
    }
  }
}
