/// Where a book sits on the reader's shelf.
///
/// Pure domain concept: no display strings live here. UI labels are derived
/// at the presentation layer (see `reading_status_label.dart` in `app/`).
enum ReadingStatus {
  /// Saved for later, not started.
  wantToRead,

  /// Currently being read.
  reading,

  /// Completed.
  finished,
}
