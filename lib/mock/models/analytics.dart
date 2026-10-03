/// Analytics data models.
/// OpenCode will replace with real calculated data from Supabase.
class ReadingPaceData {
  final List<double> values; // pages/day values
  final List<String> labels; // date labels
  final double average;
  final double? referenceAverage;

  const ReadingPaceData({
    required this.values,
    required this.labels,
    required this.average,
    this.referenceAverage,
  });
}

class ReadingActivityCell {
  final int week;
  final int dayOfWeek; // 0=M, 1=T, 2=W, 3=T, 4=F, 5=S, 6=S
  final int intensity; // 0=none, 1=light, 2=medium, 3=dark

  const ReadingActivityCell({
    required this.week,
    required this.dayOfWeek,
    required this.intensity,
  });
}

class BooksPerMonthData {
  final String month; // abbreviated month name
  final int count;

  const BooksPerMonthData({required this.month, required this.count});
}

class GenreData {
  final String name;
  final double percentage;

  const GenreData({required this.name, required this.percentage});
}

class BookLengthData {
  final String label;
  final int count;

  const BookLengthData({required this.label, required this.count});
}

class PersonalRecords {
  final int longestStreakDays;
  final String bestMonth;
  final int fastestFinishDays;
  final int longestBookPages;

  const PersonalRecords({
    required this.longestStreakDays,
    required this.bestMonth,
    required this.fastestFinishDays,
    required this.longestBookPages,
  });
}

class AnalyticsData {
  final ReadingPaceData pace;
  final List<ReadingActivityCell> activity;
  final List<BooksPerMonthData> booksPerMonth;
  final int avgPagesPerMonth;
  final int avgPagesPerActiveDay;
  final double avgMonthGrowth;
  final double avgActiveDayGrowth;
  final List<GenreData> topGenres;
  final List<BookLengthData> bookLengths;
  final PersonalRecords personalRecords;
  final int weeksActive;

  const AnalyticsData({
    required this.pace,
    required this.activity,
    required this.booksPerMonth,
    required this.avgPagesPerMonth,
    required this.avgPagesPerActiveDay,
    required this.avgMonthGrowth,
    required this.avgActiveDayGrowth,
    required this.topGenres,
    required this.bookLengths,
    required this.personalRecords,
    required this.weeksActive,
  });
}
