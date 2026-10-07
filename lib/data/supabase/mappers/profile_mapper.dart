import '../../../domain/models/user_profile.dart';
import '../supabase_repository_error.dart';

/// Translates `profiles` rows into [UserProfile] values.
///
/// ```text
/// profiles.id            -> UserProfile.id
/// profiles.display_name  -> UserProfile.name
/// profiles.avatar_url    -> UserProfile.avatarUrl
/// profiles.member_since  -> UserProfile.memberSince
/// profiles.created_at    -> UserProfile.memberSince (when member_since is null)
/// ```
///
/// Two columns are nullable in the schema while the domain model is
/// all-string and non-nullable.
///
/// `avatar_url` maps to an empty string when absent: there is no honest
/// fallback image, and the avatar already tolerates a failed load.
///
/// `member_since` means *the year this reader joined Shelf*, and the database
/// already records that fact authoritatively — `profiles.created_at` is
/// DB-managed and is written by the Phase 3.2 `on_auth_user_created` trigger at
/// the instant the auth user is created. The trigger does not populate
/// `member_since` itself, so when that column is null it is derived from
/// `created_at` rather than left blank or filled with an invented date. No
/// second, competing "join date" is introduced and the Phase 3.2 migrations
/// stay frozen.
///
/// The year is taken in the reader's own timezone, so someone who joins just
/// before New Year sees the year they actually joined.
abstract final class ProfileMapper {
  static const String selectColumns =
      'id, display_name, avatar_url, member_since, created_at';

  static UserProfile fromRow(Map<String, dynamic> row) {
    return UserProfile(
      id: _requiredString(row, 'id'),
      name: _requiredString(row, 'display_name'),
      avatarUrl: _emptyableString(row, 'avatar_url'),
      memberSince: _memberSince(row),
    );
  }

  /// The stored `member_since`, or the join year derived from `created_at`.
  static String _memberSince(Map<String, dynamic> row) {
    final stored = _emptyableString(row, 'member_since');
    if (stored.isNotEmpty) return stored;

    final createdAt = row['created_at'];
    if (createdAt is! String || createdAt.isEmpty) return '';

    final joined = DateTime.tryParse(createdAt);
    if (joined == null) return '';

    return joined.toLocal().year.toString();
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