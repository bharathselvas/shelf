import '../../../domain/models/user_profile.dart';
import '../supabase_repository_error.dart';

/// Translates `profiles` rows into [UserProfile] values.
///
/// ```text
/// profiles.id            -> UserProfile.id
/// profiles.display_name  -> UserProfile.name
/// profiles.avatar_url    -> UserProfile.avatarUrl
/// profiles.member_since  -> UserProfile.memberSince
/// ```
///
/// Two columns are nullable in the schema while the domain model is
/// all-string and non-nullable. They are mapped to empty strings rather than
/// invented values: an absent avatar has no honest fallback image, and an
/// absent `member_since` has no honest date. The Phase 3.2 signup trigger only
/// populates `display_name` and `avatar_url`, so `member_since` is empty until
/// something writes it — see the schema notes in `docs/database-schema.md`.
abstract final class ProfileMapper {
  static const String selectColumns = 'id, display_name, avatar_url, '
      'member_since';

  static UserProfile fromRow(Map<String, dynamic> row) {
    return UserProfile(
      id: _requiredString(row, 'id'),
      name: _requiredString(row, 'display_name'),
      avatarUrl: _emptyableString(row, 'avatar_url'),
      memberSince: _emptyableString(row, 'member_since'),
    );
  }

  static String _requiredString(Map<String, dynamic> row, String column) {
    final value = row[column];
    if (value is String) return value;
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'profiles.$column was expected to be text but was '
      '${value.runtimeType}.',
    );
  }

  static String _emptyableString(Map<String, dynamic> row, String column) {
    final value = row[column];
    if (value == null) return '';
    if (value is String) return value;
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'profiles.$column was expected to be text or null but was '
      '${value.runtimeType}.',
    );
  }
}