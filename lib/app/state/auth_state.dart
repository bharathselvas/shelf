import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/repositories/auth_repository.dart';

/// Whether the reader is signed in, as far as the application is concerned.
enum AuthStatus {
  /// Still restoring a persisted session. Nothing should be shown or decided
  /// yet — showing the sign-in screen here would flash it at a returning user.
  loading,

  /// Nobody is signed in. This is a normal, expected state and the reader is
  /// offered Google sign-in. It is not an error.
  unauthenticated,

  /// A Supabase session exists and RLS will authorize this reader's own rows.
  authenticated,
}

/// Application authentication state — the single boundary between Supabase
/// Auth and the widget tree.
///
/// Deliberately a plain [ChangeNotifier], matching [ShelfState]: no Riverpod,
/// no Bloc, no DI container. Widgets read [AuthScope] and never touch Supabase.
///
/// The Supabase session is the only source of truth. This class adds no
/// persistence of its own — no tokens, no user id, no "remembered" flag — so it
/// cannot disagree with Supabase Auth about who is signed in.
class AuthState extends ChangeNotifier {
  AuthState(this._auth);

  final AuthRepository _auth;

  AuthStatus _status = AuthStatus.loading;
  AuthStatus get status => _status;

  /// The Supabase Auth id of the signed-in reader, or `null` when signed out.
  String? get userId => _status == AuthStatus.authenticated
      ? _session?.userId
      : null;

  /// The most recent authentication failure, already reduced to a short,
  /// user-safe sentence. `null` when the last attempt behaved.
  String? _error;
  String? get error => _error;

  /// True while a Google sign-in attempt is in flight, so the button can show
  /// progress instead of being tapped repeatedly.
  bool _busy = false;
  bool get busy => _busy;

  AuthSession? _session;
  StreamSubscription<AuthSession>? _subscription;
  bool _disposed = false;

  /// Restores any persisted session and begins observing changes.
  ///
  /// The listener is attached *before* restoring, so a session event raised
  /// during startup cannot be missed and leave the app stuck on [loading].
  Future<void> start() async {
    _subscription = _auth.watch().listen(
      _apply,
      onError: (Object error, StackTrace _) => _fail(error),
    );
    try {
      _apply(await _auth.restore());
    } catch (e) {
      _fail(e);
      // Restoration failing leaves the session state unknown, so the reader is
      // treated as signed out. Staying on [loading] would strand them behind a
      // spinner with no way forward. The failure message is deliberately kept,
      // so the sign-in screen can say why restoration did not work.
      _setSession(const AuthSession.signedOut(), clearError: false);
    }
  }

  /// Opens Google sign-in.
  ///
  /// Completing this method does **not** mean the reader is signed in — the
  /// browser has only been opened. The authenticated state arrives via [start]'s
  /// subscription. A reader who backs out of the browser simply stays
  /// [AuthStatus.unauthenticated] with no error shown, which is the honest
  /// outcome rather than a fabricated "cancelled" message.
  Future<void> signInWithGoogle() async {
    if (_busy) return;
    _setError(null);
    _busy = true;
    _notify();
    try {
      await _auth.signInWithGoogle();
    } catch (e) {
      _fail(e);
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Signs out, clearing the Supabase session.
  ///
  /// The local session is dropped *before* the network call. Waiting for
  /// Supabase to confirm would leave the previous reader's id exposed — and
  /// their shelf on screen — for the duration of the request, and would leak
  /// that reader's data into the next session if the call failed. If the
  /// request then fails, the reader stays signed out, which is the safe
  /// direction: an error is shown, but nobody is left holding another
  /// person's shelf.
  Future<void> signOut() async {
    _busy = true;
    _setSession(const AuthSession.signedOut(), clearError: false);
    _notify();
    try {
      await _auth.signOut();
    } catch (e) {
      _fail(e);
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Applies a session and clears any stale failure message.
void _apply(AuthSession session) => _setSession(session, clearError: true);

void _setSession(AuthSession session, {required bool clearError}) {
  _session = session;
    final next = session.isAuthenticated
        ? AuthStatus.authenticated
        : AuthStatus.unauthenticated;
    if (_status == next) {
      // Same status, but the id behind it may have changed.
      _notify();
      return;
    }
    _status = next;
    // A fresh session clears the previous attempt's complaint.
    if (clearError) _setError(null);
    _notify();
  }

  /// Reduces a failure to a short, safe sentence.
  ///
  /// Never shows or logs a raw exception: a Supabase error message can echo a
  /// redirect URL carrying an authorization code, so only the exception's type
  /// is logged and only the type reaches the user. No token, id, stack trace
  /// or provider payload is ever displayed.
  void _fail(Object error) {
    debugPrint('Auth failure: ${error.runtimeType}');
    // Notified unconditionally: a failure is the one change that must always
    // become visible, even when the status itself does not move.
    _error = _messageFor(error);
    _notify();
  }

  String _messageFor(Object error) {
    if (error is AuthCancelled) {
      return 'Sign-in was cancelled.';
    }
    if (error is AuthOffline) {
      return "Couldn't reach Supabase. Check your connection and try again.";
    }
    if (error is AuthProviderUnavailable) {
      return 'Google sign-in is not available right now. Try again shortly.';
    }
    return 'Something went wrong while signing in. Please try again.';
  }

  void _setError(String? value) {
    if (_error == value) return;
    _error = value;
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _session = null;
    super.dispose();
  }
}

/// Exposes [AuthState] to the widget tree and rebuilds dependents on change.
///
/// A plain [InheritedNotifier], matching `ShelfScope`. Authenticated areas are
/// built beneath this scope, so screens can reach sign-out without any screen
/// having to know whether authentication exists.
class AuthScope extends InheritedNotifier<AuthState> {
  const AuthScope({super.key, required AuthState state, required super.child})
    : super(notifier: state);

  /// The shared auth state. Depends on this widget, so callers rebuild.
  static AuthState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AuthScope>();
    assert(scope != null, 'No AuthScope found in context');
    return scope!.notifier!;
  }

  /// Reads the shared auth state without subscribing to rebuilds. For callbacks.
  static AuthState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AuthScope>();
    assert(scope != null, 'No AuthScope found in context');
    return scope!.notifier!;
  }

  /// The shared auth state, or `null` when there is none.
  ///
  /// Mock mode is built without an [AuthScope] at all, so screens that offer a
  /// session-only action must ask this way rather than assume one. Using
  /// [read] unconditionally would assert in mock mode.
  static AuthState? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AuthScope>()?.notifier;
}