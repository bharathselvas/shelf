import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/repositories/auth_repository.dart';

/// Supabase-backed [AuthRepository]: Google sign-in through Supabase Auth.
///
/// Google is only the identity provider. Supabase Auth remains the
/// authentication and session authority, so what reaches the repositories is a
/// Supabase session and, through it, `auth.uid()` — never a Google account id,
/// a locally minted JWT or anything Flutter invented. The
/// `auth.users.id -> profiles.id -> user_books.user_id` chain is therefore
/// exactly the Phase 3.2 design, unchanged.
///
/// The session id is read from `auth.currentSession` inside this class. No
/// caller can supply one, so there is no way for the UI to ask "give me user
/// X's shelf".
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  /// Where Google returns the reader after authenticating.
  ///
  /// Supabase Auth redirects here with an authorization code; the deep link
  /// observer installed by `Supabase.initialize` exchanges it for a session.
  ///
  /// The scheme is the platform's own application identifier — the Android
  /// `applicationId` and the iOS bundle id are both `app.shelf.reader`, so one
  /// value serves both. It must be kept in step with three places:
  ///
  /// * `android/app/src/main/AndroidManifest.xml` — the OAuth `intent-filter`
  /// * `ios/Runner/Info.plist` — `CFBundleURLTypes`
  /// * Supabase dashboard → Authentication → URL Configuration → Redirect URLs,
  ///   as `app.shelf.reader://login-callback`
  ///
  /// No client id, client secret or invented redirect exists here: Google
  /// credentials belong to the Supabase project, never to the app bundle.
  static const String oauthRedirectUri = 'app.shelf.reader://login-callback';

  @override
  Stream<AuthSession> watch() {
    // Supabase Auth surfaces failures on this same stream — notably when a
    // redirect arrives carrying `error=access_denied` instead of a code. They
    // are translated here so the application layer only ever sees the domain
    // failure types and never a Supabase exception.
    return _client.auth.onAuthStateChange
        .map((state) => _sessionOf(state.session))
        .transform(
          StreamTransformer<AuthSession, AuthSession>.fromHandlers(
            handleError: (error, stackTrace, sink) =>
                sink.addError(_translate(error), stackTrace),
          ),
        );
  }

  @override
  Future<AuthSession> restore() async {
    // `currentSession` is the session Supabase Auth restored from its own
    // storage during initialization. It is not a token read by this app — the
    // value is only ever used as a boolean "is somebody signed in", and the id
    // is handed to RLS as a JWT claim, never transmitted separately.
    return _sessionOf(_client.auth.currentSession);
  }

  @override
  Future<void> signInWithGoogle() async {
    try {
      // The boolean this returns reports only whether the browser opened. The
      // result of the sign-in arrives on [watch], so it is deliberately
      // ignored here rather than being mistaken for a completed sign-in.
      await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: oauthRedirectUri,
        // Google sign-in must happen in the real browser: Google rejects
        // embedded webviews. External application also keeps the reader's
        // Google credentials off an app-controlled surface.
        authScreenLaunchMode: LaunchMode.externalApplication,
        scopes: 'email profile',
      );
    } catch (e) {
      throw _translate(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      // `global` also revokes the refresh token server-side, so a signed-out
      // device cannot silently resume the session later.
      await _client.auth.signOut(scope: SignOutScope.global);
    } catch (e) {
      throw _translate(e);
    }
  }

  /// Maps a Supabase failure onto a domain failure type.
  ///
  /// Only the error's *code* and type are inspected. Its message is never read
  /// into a value that could be shown or logged, because an OAuth failure
  /// message can contain the redirect URL and its authorization code.
  Object _translate(Object error) {
    if (error is AuthCancelled ||
        error is AuthOffline ||
        error is AuthProviderUnavailable) {
      return error;
    }

    if (error is AuthException) {
      final code = error.code ?? '';
      // Google (and the OAuth flow generally) report a declined consent
      // screen as access_denied. That is a cancellation, not a failure.
      if (code.contains('access_denied')) return const AuthCancelled();
      if (code.contains('provider') &&
          (code.contains('not_enabled') || code.contains('not_found'))) {
        return const AuthProviderUnavailable();
      }
      return const AuthProviderUnavailable();
    }

    // SocketException, ClientException, TimeoutException and friends all mean
    // the same thing to a reader: the service could not be reached.
    if (error is SocketException ||
        error is HttpException ||
        error is TimeoutException) {
      return const AuthOffline();
    }

    return error;
  }

  AuthSession _sessionOf(Session? session) {
    final user = session?.user;
    if (user == null) return const AuthSession.signedOut();
    return AuthSession.signedIn(user.id);
  }
}