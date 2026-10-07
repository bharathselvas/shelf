import 'package:shelf/domain/models/user_profile.dart';
import 'package:shelf/domain/repositories/profile_repository.dart';

/// In-memory [ProfileRepository]: a single static reader identity.
class MockProfileRepository implements ProfileRepository {
  const MockProfileRepository();

  static const UserProfile profile = UserProfile(
    id: 'user-001',
    name: 'Alex Chen',
    avatarUrl: 'https://i.pravatar.cc/150?img=47',
    memberSince: '2019',
  );

  @override
  Future<UserProfile> getProfile() async => profile;
}
