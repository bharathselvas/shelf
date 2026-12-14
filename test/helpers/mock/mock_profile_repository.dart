import 'package:shelf/domain/models/user_profile.dart';
import 'package:shelf/domain/repositories/profile_repository.dart';

/// In-memory [ProfileRepository]: a single reader identity.
///
/// Mutable so tests can exercise the profile editor the same way the app does —
/// a rename through [saveProfile] is observable on the next [getProfile].
class MockProfileRepository implements ProfileRepository {
  MockProfileRepository([UserProfile? initial]) : _profile = initial ?? profile;

  static const UserProfile profile = UserProfile(
    id: 'user-001',
    name: 'Alex Chen',
    avatarUrl: 'https://i.pravatar.cc/150?img=47',
    memberSince: '2019',
  );

  UserProfile _profile;

  @override
  Future<UserProfile> getProfile() async => _profile;

  @override
  Future<void> saveProfile(UserProfile next) async {
    final name = next.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(
        next.name,
        'name',
        'Profile name must be non-empty.',
      );
    }
    // Mirrors the local backend: a rename never rewrites the join date.
    _profile = next.copyWith(name: name, avatarUrl: next.avatarUrl.trim());
  }
}
