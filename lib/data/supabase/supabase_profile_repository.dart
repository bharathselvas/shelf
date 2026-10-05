import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/user_profile.dart';
import '../../domain/repositories/profile_repository.dart';
import 'mappers/profile_mapper.dart';
import 'supabase_auth_context.dart';
import 'supabase_error_translator.dart';
import 'supabase_repository_error.dart';

/// Supabase-backed [ProfileRepository] over the `profiles` table.
///
/// Row creation is deliberately *not* duplicated here. The Phase 3.2
/// `on_auth_user_created` trigger inserts the profile when the auth user is
/// created, so this repository only reads — even though the RLS policy would
/// permit a self-insert as a repair path. Re-creating users here would fork
/// the identity source of truth.
///
/// Consequently a signed-in user with no profile row yields
/// [SupabaseFailureKind.notFound] rather than an invented identity. The
/// contract returns a non-nullable `UserProfile`, so "no profile" has to be
/// expressed as an error — it cannot be silently defaulted to a fake reader.
class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<UserProfile> getProfile() async {
    final userId = await requireAuthenticatedUserId(_client);
    try {
      final response = await _client
          .from('profiles')
          .select(ProfileMapper.selectColumns)
          .eq('id', userId)
          .limit(1);

      if (response.isEmpty) {
        throw SupabaseRepositoryException(
          SupabaseFailureKind.notFound,
          'No profiles row exists for the signed-in user. The Phase 3.2 signup '
          'trigger should have created one.',
        );
      }
      return ProfileMapper.fromRow(response.first);
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }
}