import '../models/user_profile.dart';

/// Contract for reader identity, regardless of where it is stored.
///
/// [saveProfile] exists because the reader owns their own identity: Shelf has no
/// account, so the display name has to be something they can actually set, not
/// a placeholder the build ships with. Backends that cannot write (a read-only
/// mirror) report that rather than pretending to have saved.
abstract class ProfileRepository {
  Future<UserProfile> getProfile();

  /// Persists [profile], replacing the stored identity.
  Future<void> saveProfile(UserProfile profile);
}
