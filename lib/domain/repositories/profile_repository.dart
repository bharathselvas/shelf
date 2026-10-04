import '../models/user_profile.dart';

/// Contract for reader identity, regardless of where it is stored.
abstract class ProfileRepository {
  Future<UserProfile> getProfile();
}
