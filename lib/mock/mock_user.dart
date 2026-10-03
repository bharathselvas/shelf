import 'models/user_profile.dart';

/// Mock user data. OpenCode will replace with real Supabase auth user.
class MockUser {
  MockUser._();

  static const UserProfile profile = UserProfile(
    id: 'user-001',
    name: 'Alex Chen',
    avatarUrl: 'https://i.pravatar.cc/150?img=47',
    memberSince: '2019',
    booksRead: 127,
    totalPages: 38400,
    currentStreakDays: 14,
    readingGoal: 52,
    booksCompletedThisYear: 47,
  );
}
