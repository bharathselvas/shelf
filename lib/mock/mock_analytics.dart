import 'models/analytics.dart';

/// Mock analytics data matching Figma analytics screen.
/// OpenCode will replace with real calculations from Supabase reading logs.
class MockAnalytics {
  MockAnalytics._();

  static const AnalyticsData monthData = AnalyticsData(
    pace: ReadingPaceData(
      values: [18, 28, 22, 35, 30, 42, 25, 38, 45, 32, 28, 36, 40, 50, 35, 48, 30, 55, 42, 38, 44, 52, 35, 40, 46, 50, 42, 38, 32, 45],
      labels: ['Jan 1', 'Jan 10', 'Jan 20', 'Jan 31'],
      average: 32,
      referenceAverage: 28,
    ),
    activity: _activityGrid,
    booksPerMonth: [
      BooksPerMonthData(month: 'J', count: 3),
      BooksPerMonthData(month: 'F', count: 4),
      BooksPerMonthData(month: 'M', count: 5),
      BooksPerMonthData(month: 'A', count: 3),
      BooksPerMonthData(month: 'M', count: 6),
      BooksPerMonthData(month: 'J', count: 4),
      BooksPerMonthData(month: 'J', count: 5),
      BooksPerMonthData(month: 'A', count: 7),
      BooksPerMonthData(month: 'S', count: 6),
      BooksPerMonthData(month: 'O', count: 8),
      BooksPerMonthData(month: 'N', count: 5),
    ],
    avgPagesPerMonth: 1247,
    avgPagesPerActiveDay: 38,
    avgMonthGrowth: 12,
    avgActiveDayGrowth: 5,
    topGenres: [
      GenreData(name: 'Fic', percentage: 50),
      GenreData(name: 'Non', percentage: 28),
      GenreData(name: 'Sci', percentage: 22),
    ],
    bookLengths: [
      BookLengthData(label: 'Short (<250p)', count: 5),
      BookLengthData(label: 'Medium', count: 11),
      BookLengthData(label: 'Long (>500p)', count: 2),
    ],
    personalRecords: PersonalRecords(
      longestStreakDays: 23,
      bestMonth: 'March 2024',
      fastestFinishDays: 2,
      longestBookPages: 847,
    ),
    weeksActive: 12,
  );

  static const List<ReadingActivityCell> _activityGrid = [
    // Week 1
    ReadingActivityCell(week: 0, dayOfWeek: 0, intensity: 0),
    ReadingActivityCell(week: 0, dayOfWeek: 1, intensity: 2),
    ReadingActivityCell(week: 0, dayOfWeek: 2, intensity: 1),
    ReadingActivityCell(week: 0, dayOfWeek: 3, intensity: 3),
    ReadingActivityCell(week: 0, dayOfWeek: 4, intensity: 2),
    ReadingActivityCell(week: 0, dayOfWeek: 5, intensity: 0),
    ReadingActivityCell(week: 0, dayOfWeek: 6, intensity: 1),
    // Week 2
    ReadingActivityCell(week: 1, dayOfWeek: 0, intensity: 3),
    ReadingActivityCell(week: 1, dayOfWeek: 1, intensity: 2),
    ReadingActivityCell(week: 1, dayOfWeek: 2, intensity: 3),
    ReadingActivityCell(week: 1, dayOfWeek: 3, intensity: 1),
    ReadingActivityCell(week: 1, dayOfWeek: 4, intensity: 2),
    ReadingActivityCell(week: 1, dayOfWeek: 5, intensity: 3),
    ReadingActivityCell(week: 1, dayOfWeek: 6, intensity: 0),
    // Week 3
    ReadingActivityCell(week: 2, dayOfWeek: 0, intensity: 1),
    ReadingActivityCell(week: 2, dayOfWeek: 1, intensity: 3),
    ReadingActivityCell(week: 2, dayOfWeek: 2, intensity: 2),
    ReadingActivityCell(week: 2, dayOfWeek: 3, intensity: 3),
    ReadingActivityCell(week: 2, dayOfWeek: 4, intensity: 1),
    ReadingActivityCell(week: 2, dayOfWeek: 5, intensity: 2),
    ReadingActivityCell(week: 2, dayOfWeek: 6, intensity: 3),
    // Week 4
    ReadingActivityCell(week: 3, dayOfWeek: 0, intensity: 2),
    ReadingActivityCell(week: 3, dayOfWeek: 1, intensity: 0),
    ReadingActivityCell(week: 3, dayOfWeek: 2, intensity: 3),
    ReadingActivityCell(week: 3, dayOfWeek: 3, intensity: 2),
    ReadingActivityCell(week: 3, dayOfWeek: 4, intensity: 3),
    ReadingActivityCell(week: 3, dayOfWeek: 5, intensity: 1),
    ReadingActivityCell(week: 3, dayOfWeek: 6, intensity: 2),
    // Week 5
    ReadingActivityCell(week: 4, dayOfWeek: 0, intensity: 3),
    ReadingActivityCell(week: 4, dayOfWeek: 1, intensity: 2),
    ReadingActivityCell(week: 4, dayOfWeek: 2, intensity: 1),
    ReadingActivityCell(week: 4, dayOfWeek: 3, intensity: 3),
    ReadingActivityCell(week: 4, dayOfWeek: 4, intensity: 2),
    ReadingActivityCell(week: 4, dayOfWeek: 5, intensity: 0),
    ReadingActivityCell(week: 4, dayOfWeek: 6, intensity: 1),
    // Week 6
    ReadingActivityCell(week: 5, dayOfWeek: 0, intensity: 2),
    ReadingActivityCell(week: 5, dayOfWeek: 1, intensity: 3),
    ReadingActivityCell(week: 5, dayOfWeek: 2, intensity: 2),
    ReadingActivityCell(week: 5, dayOfWeek: 3, intensity: 1),
    ReadingActivityCell(week: 5, dayOfWeek: 4, intensity: 0),
    ReadingActivityCell(week: 5, dayOfWeek: 5, intensity: 2),
    ReadingActivityCell(week: 5, dayOfWeek: 6, intensity: 3),
    // Week 7
    ReadingActivityCell(week: 6, dayOfWeek: 0, intensity: 1),
    ReadingActivityCell(week: 6, dayOfWeek: 1, intensity: 2),
    ReadingActivityCell(week: 6, dayOfWeek: 2, intensity: 3),
    ReadingActivityCell(week: 6, dayOfWeek: 3, intensity: 2),
    ReadingActivityCell(week: 6, dayOfWeek: 4, intensity: 1),
    ReadingActivityCell(week: 6, dayOfWeek: 5, intensity: 3),
    ReadingActivityCell(week: 6, dayOfWeek: 6, intensity: 2),
    // Week 8
    ReadingActivityCell(week: 7, dayOfWeek: 0, intensity: 0),
    ReadingActivityCell(week: 7, dayOfWeek: 1, intensity: 1),
    ReadingActivityCell(week: 7, dayOfWeek: 2, intensity: 2),
    ReadingActivityCell(week: 7, dayOfWeek: 3, intensity: 3),
    ReadingActivityCell(week: 7, dayOfWeek: 4, intensity: 2),
    ReadingActivityCell(week: 7, dayOfWeek: 5, intensity: 1),
    ReadingActivityCell(week: 7, dayOfWeek: 6, intensity: 0),
  ];
}
