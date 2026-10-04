import '../../domain/models/reading_status.dart';

/// Display strings for [ReadingStatus].
///
/// Lives outside the domain on purpose: the domain enum must not know how it
/// is rendered. Presentation code imports this, never the reverse.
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
