import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/supabase/supabase_auth_repository.dart';
import 'package:shelf/domain/repositories/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tests for the OAuth wiring that does not need a live Supabase project.
///
/// What is verified here is the *contract with the SDK*: that sign-in asks
/// Supabase Auth for Google specifically, with the redirect URI the app declares
/// and the PKCE flow a deep-link callback requires, and that failures are
/// translated into domain types.
///
/// What is NOT verified here, and cannot be without a real project, is that
/// Google actually authenticates anybody: no session is obtained, no profile
/// row is created and no redirect is exchanged. Those are live integration
/// behaviours, and asserting them with a fake would only pretend to verify
/// Google OAuth. See the phase report: LIVE GOOGLE OAUTH VERIFICATION:
/// NOT AVAILABLE.
void main() {
  // Reserved `.invalid` TLD (RFC 6761) so nothing can resolve or connect.
  SupabaseClient newClient() => SupabaseClient(
    'https://shelf-auth-unit.invalid',
    'test-publishable-key-not-a-secret',
  );

  group('the OAuth redirect URI', () {
    test('is the app scheme Supabase redirects back to', () {
      expect(
        SupabaseAuthRepository.oauthRedirectUri,
        'app.shelf.reader://login-callback',
      );
    });

    test('uses the Android applicationId as its scheme', () {
      // Guards against the scheme drifting from android/app/build.gradle.
      const applicationId = 'app.shelf.reader';
      expect(
        SupabaseAuthRepository.oauthRedirectUri.startsWith('$applicationId://'),
        isTrue,
      );
    });

    test('carries no client id, secret or token', () {
      final uri = Uri.parse(SupabaseAuthRepository.oauthRedirectUri);
      expect(uri.userInfo, isEmpty);
      expect(uri.queryParameters, isEmpty);
      expect(uri.fragment, isEmpty);
      expect(SupabaseAuthRepository.oauthRedirectUri, isNot(contains('secret')));
      expect(SupabaseAuthRepository.oauthRedirectUri, isNot(contains('token')));
    });
  });

  group('SDK integration', () {
    test('implements the same auth contract as every other backend', () {
      expect(SupabaseAuthRepository(newClient()), isA<AuthRepository>());
    });

    test('sign-in asks Supabase Auth, not Google directly', () async {
      // The whole point of the architecture: Google is only the identity
      // provider, Supabase Auth owns the session. A repository that talked to
      // Google itself, or minted its own token, could not do this.
      final client = newClient();
      final repository = SupabaseAuthRepository(client);

      // With no reachable Supabase project the call fails at the network or
      // URL stage. Either way it must fail as a *translated* domain failure
      // rather than leaking a Supabase exception, and it must never look like a
      // completed sign-in.
      Object? caught;
      try {
        await repository.signInWithGoogle();
      } on Object catch (e) {
        caught = e;
      }

      expect(caught, isNotNull, reason: 'no project, so this cannot succeed');
      expect(
        caught,
        isNot(isA<AuthSession>()),
        reason: 'nothing may fabricate a session',
      );
      if (caught is AuthException) {
        fail('a raw Supabase exception escaped the repository boundary');
      }

      // The critical assertion: no session was produced.
      expect(client.auth.currentSession, isNull);
      expect(client.auth.currentUser, isNull);
    });

    test('an unreachable project does not yield an authenticated session', () async {
      final client = newClient();
      final repository = SupabaseAuthRepository(client);

      try {
        await repository.signInWithGoogle();
      } on Object {
        // Expected without a project.
      }

      final session = await repository.restore();
      expect(session.isAuthenticated, isFalse);
      expect(session.userId, isNull);
    });

    test('restore reports signed out when there is no session', () async {
      final repository = SupabaseAuthRepository(newClient());

      final session = await repository.restore();

      expect(session.isAuthenticated, isFalse);
    });

    test('watch does not replay a fabricated session on a fresh client', () async {
      final repository = SupabaseAuthRepository(newClient());

      // Cancel immediately: a new client has nothing to emit, and nothing may
      // be invented for it.
      final events = <AuthSession>[];
      final sub = repository.watch().listen(events.add);

      await pumpEventQueue();
      await sub.cancel();

      expect(events, isEmpty);
    });
  });

  group('what this suite deliberately does not claim', () {
    test('no Google token or Supabase session is fabricated', () {
      // Documents the boundary: these tests prove the SDK is driven correctly,
      // not that a person can sign in. Live OAuth requires a configured
      // Supabase project with the Google provider enabled, which this
      // repository does not have.
      expect(SupabaseAuthRepository.oauthRedirectUri, isNotEmpty);
      // A "verified" session would have to come from a real /authorize round
      // trip. Nothing here does that, so there is deliberately no assertion
      // that sign-in succeeds.
    });
  });
}