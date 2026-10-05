import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_repository_error.dart';

/// Resolves the id of the signed-in user for queries against user-owned tables.
///
/// Ownership is never taken from the UI or from application state. The id
/// always comes from the Supabase session, and it is used only to *narrow* a
/// query — `profiles` and `user_books` additionally enforce
/// `auth.uid() = id` / `auth.uid() = user_id` through Phase 3.2 RLS, so a wrong
/// or forged id here changes nothing.
///
/// Throws [SupabaseRepositoryException] with
/// [SupabaseFailureKind.unauthenticated] when there is no session. It never
/// fabricates a user, never substitutes a placeholder id and never reaches for
/// a privileged key: with no session, user-owned data is simply unreachable.
Future<String> requireAuthenticatedUserId(SupabaseClient client) async {
  // Fast path: the session is already in memory.
  final current = client.auth.currentUser;
  if (current != null) return current.id;

  // A stored session may not have been restored into memory yet. Only ask the
  // auth server when a session token actually exists, so a genuinely
  // signed-out app never makes a pointless network round trip — and never
  // mistakes a network failure for "signed out".
  if (client.auth.currentSession?.accessToken == null) {
    throw const SupabaseRepositoryException.unauthenticated();
  }

  try {
    final response = await client.auth.getUser();
    final user = response.user;
    if (user == null) {
      throw const SupabaseRepositoryException.unauthenticated(
        'The stored session resolved to no user.',
      );
    }
    return user.id;
  } on AuthException catch (e) {
    // A session exists but the auth server refused it (expired or revoked).
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unauthenticated,
      'The stored session was rejected by the auth server: ${e.message}',
    );
  } catch (e) {
    throw SupabaseRepositoryException(
      SupabaseFailureKind.network,
      'Could not reach the Supabase auth server while restoring the session.',
    );
  }
}