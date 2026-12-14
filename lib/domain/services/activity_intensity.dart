import '../models/reading_activity.dart';

/// How much reading a day holds, and how that maps to a heatmap intensity.
///
/// This lives in the domain layer, not in a widget, because the scale is a
/// statement about the reader's data rather than about how it is drawn. The
/// heatmap widget and the legend both ask this, so a band can never be defined
/// twice with two different meanings.
///
/// ## The activity definition
///
/// A day is **active** when the reader's persisted reading history records at
/// least one reading session that *started* on that local calendar day. The
/// day's figures are:
///
/// * **duration** — the sum of `ended_at - started_at` over those sessions;
/// * **pages** — the sum of `max(end_page - start_page, 0)` over them;
/// * **sessions** — how many of them there were.
///
/// The source is the `reading_sessions` table and nothing else. Page *progress*
/// (`shelf_entries.current_page`) is a reader's current position in a book, not
/// a history of reading, so it is never summed here — doing so would count the
/// same pages twice. There is no stored `pages_read` column either: pages and
/// duration are derived from the session's own page range and instants, so
/// there is no second copy of the same fact to disagree with.
///
/// ## Local days, not UTC days
///
/// Days are the reader's own calendar days. The repository groups on
/// `date(started_at, 'localtime')`, which converts each stored UTC instant to
/// the reader's local day *before* grouping. That is what keeps a session
/// started at 23:40 local in the evening it was read, and it stays correct
/// across daylight-saving transitions because the conversion is applied to the
/// instant itself rather than by adding a fixed offset.
///
/// ## Midnight-crossing sessions
///
/// A session is attributed in full to the day it **started**. Splitting it
/// across two days would either double-count its time or invent a partial
/// session that was never recorded. The rule is therefore: the whole session
/// lands on its start day, and the end day is untouched by it.
class ActivityIntensity {
  const ActivityIntensity._();

  /// The number of bands, including the empty one.
  static const int bandCount = 5;

  /// Upper bound, in minutes, of each band.
  ///
  /// The bands are **absolute**, not relative to the reader's best day: a
  /// relative scale would show a reader with one 12-minute session as their
  /// "busiest ever", which claims a record the data does not support. Because
  /// the bands are absolute, a colour means the same amount of reading on
  /// every month and in every period.
  static const List<int> bandUpperMinutes = [0, 15, 30, 60];

  /// The intensity band for [readingTime].
  ///
  /// | band | minutes | meaning |
  /// |------|---------|---------|
  /// | 0    | 0       | no reading |
  /// | 1    | 1–15    | light |
  /// | 2    | 16–30   | moderate |
  /// | 3    | 31–60   | heavy |
  /// | 4    | 60+     | highest |
  static int level(Duration readingTime) {
    // Any positive duration is reading. Comparing whole minutes would floor a
    // short session to zero and band it as "no reading" — a day that has a
    // recorded session would then be drawn as an empty cell while the day
    // itself counted as active.
    if (readingTime <= Duration.zero) return 0;
    final minutes = readingTime.inMinutes;
    if (minutes <= bandUpperMinutes[1]) return 1;
    if (minutes <= bandUpperMinutes[2]) return 2;
    if (minutes <= bandUpperMinutes[3]) return 3;
    return 4;
  }

  /// A human label for a band, for the legend and for accessibility.
  static String labelForLevel(int level) => switch (level) {
    0 => 'No reading',
    1 => 'Up to 15 minutes',
    2 => '16 to 30 minutes',
    3 => '31 to 60 minutes',
    _ => 'More than 60 minutes',
  };

  /// A short label for a band, for the legend's swatches.
  static String shortLabelForLevel(int level) => switch (level) {
    0 => 'None',
    1 => '1–15 min',
    2 => '16–30 min',
    3 => '31–60 min',
    _ => '60+ min',
  };

  /// The full band table, as text.
  ///
  /// A colour ramp on its own only says that *more is darker*; it does not say
  /// what the middle swatch means. Spelling the bands out keeps the scale
  /// readable without a legend eating a row of the card, and puts the numbers
  /// where assistive technology can reach them instead of leaving them in the
  /// colours alone.
  static String get scaleDescription =>
      [for (var level = 0; level < bandCount; level++) labelForLevel(level)]
          .join(', ');

  /// The activity for [day] in [activity], or an empty day when there is none.
  static DailyReadingActivity activityFor(
    List<DailyReadingActivity> activity,
    DateTime day,
  ) {
    final key = localDayKey(day);
    for (final entry in activity) {
      if (entry.key == key) return entry;
    }
    return DailyReadingActivity.empty(day);
  }
}
