/// User profile data model.
/// OpenCode will replace with real Supabase auth user data.
class UserProfile {
  final String id;
  final String name;
  final String avatarUrl;
  final String memberSince;
  final int booksRead;
  final int totalPages;
  final int currentStreakDays;
  final int readingGoal;
  final int booksCompletedThisYear;

  const UserProfile({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.memberSince,
    required this.booksRead,
    required this.totalPages,
    required this.currentStreakDays,
    required this.readingGoal,
    required this.booksCompletedThisYear,
  });

  double get goalProgress => readingGoal > 0
      ? booksCompletedThisYear / readingGoal
      : 0.0;

  String get goalLabel =>
      '$booksCompletedThisYear of $readingGoal books';
}
