/// The authentication session, as the application sees it.
///
/// Purely a fact about "is somebody signed in, and as whom". It deliberately
/// carries no tokens: the Supabase session is the single holder of those, and
/// nothing in the application or presentation layers ever needs to read one.
class AuthSession {
  /// The authenticated user's Supabase Auth id (`auth.users.id`), or `null`
  /// when nobody is signed in.
  final String? userId;

  const AuthSession._(this.userId);

  /// Nobody is signed in. This is a normal state, not an error.
  const AuthSession.signedOut() : this._(null);

  /// [userId] is signed in. It is always the Supabase Auth id — the same value
  /// RLS compares against `auth.uid()` — never an id supplied by the caller.
  const AuthSession.signedIn(String userId) : this._(userId);

  bool get isAuthenticated => userId != null;

  @override
  String toString() =>
      isAuthenticated ? 'AuthSession.signedIn' : 'AuthSession.signedOut';
}

/// Contract for the app's identity provider, regardless of which one is used.
///
/// This mirrors the existing repository contracts: the application layer talks
/// to this abstract interface, and the concrete backend that satisfies it lives
/// in `lib/data/`. That keeps `lib/app/` free of any backend import, so this
/// file stays pure Dart like the rest of `lib/domain/`.
///
/// Google is only the *identity provider*. Authentication authority — who is
/// signed in, and for how long — always stays with Supabase Auth, so the
/// existing repositories keep deriving ownership from `auth.uid()` and RLS
/// keeps being the thing that actually authorizes a row.
abstract class AuthRepository {
  /// Emits the current session, then every subsequent change (sign-in,
  /// sign-out, token refresh).
  Stream<AuthSession> watch();

  /// Resolves any session Supabase Auth has persisted, so a returning user is
  /// not sent through sign-in again.
  ///
  /// Supabase Auth owns session persistence; nothing here stores tokens.
  Future<AuthSession> restore();

  /// Starts Google sign-in through Supabase Auth.
  ///
  /// Returns once the sign-in page has been opened. That is *not* the outcome:
  /// the user still has to authenticate with Google, so success arrives via
  /// [watch]. Cancelling the browser simply produces no event and leaves the
  /// session signed out.
  Future<void> signInWithGoogle();

  /// Clears the Supabase session, ending authenticated access.
  Future<void> signOut();
}

/// The reader declined or dismissed Google sign-in.
class AuthCancelled implements Exception {
  const AuthCancelled();
}

/// Supabase could not be reached, so the session state is unknown.
class AuthOffline implements Exception {
  const AuthOffline();
}

/// Google sign-in is disabled or not yet configured on the Supabase project.
class AuthProviderUnavailable implements Exception {
  const AuthProviderUnavailable();
}