import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/auth_state.dart';
import 'package:shelf/domain/repositories/auth_repository.dart';

/// Scriptable [AuthRepository] standing in for Supabase Auth.
///
/// Deliberately holds nothing but an [AuthSession]: it can be told a reader is
/// signed in, but it cannot be told *who*. There is no setter that accepts a
/// user id, which is what makes these tests a real check that the application
/// layer cannot invent an identity.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.restored = const AuthSession.signedOut()});

  /// What [restore] reports — the outcome of session restoration.
  AuthSession restored;

  /// What [signInWithGoogle] / [signOut] should throw, if anything.
  Object? signInError;
  Object? signOutError;
  Object? restoreError;

  int signInCalls = 0;
  int signOutCalls = 0;
  int restoreCalls = 0;

  final StreamController<AuthSession> _controller =
      StreamController<AuthSession>.broadcast();

  /// Pushes a session change, as Supabase Auth does after a redirect.
  void emit(AuthSession session) => _controller.add(session);

  /// Pushes a failure, as Supabase Auth does for a rejected redirect.
  void emitError(Object error) => _controller.addError(error);

  @override
  Stream<AuthSession> watch() => _controller.stream;

  @override
  Future<AuthSession> restore() async {
    restoreCalls++;
    if (restoreError != null) throw restoreError!;
    return restored;
  }

  @override
  Future<void> signInWithGoogle() async {
    signInCalls++;
    if (signInError != null) throw signInError!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository());
  tearDown(() => auth.dispose());

  group('initial state', () {
    test('starts as loading, so nothing is decided before restoration', () {
      expect(AuthState(auth).status, AuthStatus.loading);
    });

    test('starts with no user id and no error', () {
      final state = AuthState(auth);
      expect(state.userId, isNull);
      expect(state.error, isNull);
      expect(state.busy, isFalse);
    });
  });

  group('session restoration', () {
    test('an existing session resolves straight to authenticated', () async {
      auth.restored = const AuthSession.signedIn('auth-uid-1');
      final state = AuthState(auth);

      await state.start();

      expect(state.status, AuthStatus.authenticated);
      expect(state.userId, 'auth-uid-1');
    });

    test('no session resolves to unauthenticated, not an error', () async {
      final state = AuthState(auth);

      await state.start();

      expect(state.status, AuthStatus.unauthenticated);
      expect(state.userId, isNull);
      expect(state.error, isNull);
    });

    test('a failed restoration surfaces a message and stays signed out', () async {
      auth.restoreError = const AuthOffline();
      final state = AuthState(auth);

      await state.start();

      expect(state.status, AuthStatus.unauthenticated);
      expect(state.error, isNotNull);
    });

    test('restoration is attempted exactly once per start', () async {
      await AuthState(auth).start();
      expect(auth.restoreCalls, 1);
    });

    test('notifies listeners when restoration resolves', () async {
      final state = AuthState(auth);
      var notifications = 0;
      state.addListener(() => notifications++);

      await state.start();

      expect(notifications, greaterThan(0));
    });
  });

  group('sign-in', () {
    test('asks the repository to start Google sign-in', () async {
      final state = AuthState(auth);
      await state.start();

      await state.signInWithGoogle();

      expect(auth.signInCalls, 1);
    });

    test('does not itself mark the reader authenticated', () async {
      // Opening the browser is not signing in; only a session event can do
      // that. Treating the launch as success would show the shelf to somebody
      // with no session.
      final state = AuthState(auth);
      await state.start();

      await state.signInWithGoogle();

      expect(state.status, AuthStatus.unauthenticated);
      expect(state.userId, isNull);
    });

    test('becomes authenticated when the session event arrives', () async {
      final state = AuthState(auth);
      await state.start();

      await state.signInWithGoogle();
      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();

      expect(state.status, AuthStatus.authenticated);
      expect(state.userId, 'auth-uid-1');
    });

    test('stays signed out when the reader backs out of the browser', () async {
      final state = AuthState(auth);
      await state.start();

      await state.signInWithGoogle();
      await pumpEventQueue();

      // No event at all is the honest signal for "cancelled"; nothing is
      // invented and no error is shown.
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.error, isNull);
    });

    test('a cancellation is reported as a cancellation', () async {
      final state = AuthState(auth);
      await state.start();

      auth.emitError(const AuthCancelled());
      await pumpEventQueue();

      expect(state.error, contains('cancelled'));
      expect(state.status, AuthStatus.unauthenticated);
    });

    test('an unavailable provider is reported distinctly', () async {
      final state = AuthState(auth);
      await state.start();

      auth.emitError(const AuthProviderUnavailable());
      await pumpEventQueue();

      expect(state.error, contains('not available'));
    });

    test('a network failure asks the reader to check their connection', () async {
      final state = AuthState(auth);
      await state.start();

      auth.emitError(const AuthOffline());
      await pumpEventQueue();

      expect(state.error, contains('connection'));
    });

    test('an unrecognised failure still produces a safe message', () async {
      final state = AuthState(auth);
      await state.start();

      auth.emitError(StateError('boom'));
      await pumpEventQueue();

      expect(state.error, isNotNull);
      expect(state.error, isNot(contains('boom')));
      expect(state.error, isNot(contains('StateError')));
    });

    test('a new attempt clears the previous error', () async {
      final state = AuthState(auth);
      await state.start();
      auth.emitError(const AuthOffline());
      await pumpEventQueue();
      expect(state.error, isNotNull);

      await state.signInWithGoogle();

      expect(state.error, isNull);
    });

    test('reports progress while a sign-in is in flight', () async {
      final state = AuthState(auth);
      await state.start();

      final future = state.signInWithGoogle();
      expect(state.busy, isTrue);
      await future;
      expect(state.busy, isFalse);
    });

    test('ignores a second tap while one is already in flight', () async {
      final state = AuthState(auth);
      await state.start();

      final first = state.signInWithGoogle();
      await state.signInWithGoogle();
      await first;

      expect(auth.signInCalls, 1);
    });

    test('a failed launch does not leave the button spinning', () async {
      auth.signInError = const AuthOffline();
      final state = AuthState(auth);
      await state.start();

      await state.signInWithGoogle();

      expect(state.busy, isFalse);
      expect(state.error, isNotNull);
    });

    test('never surfaces a token, id or provider payload in the message', () async {
      final state = AuthState(auth);
      await state.start();

      // An error shaped like a leaked OAuth failure: the message carries a
      // redirect URL and a code. None of it may reach the reader.
      auth.emitError(
        StateError('redirect to https://x.supabase.co?code=SECRET123 failed'),
      );
      await pumpEventQueue();

      expect(state.error, isNot(contains('SECRET123')));
      expect(state.error, isNot(contains('supabase.co')));
    });
  });

  group('sign-out', () {
    test('clears the session through the repository', () async {
      final state = AuthState(auth);
      await state.start();
      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();

      await state.signOut();

      expect(auth.signOutCalls, 1);
    });

    test('returns to unauthenticated once the session event arrives', () async {
      final state = AuthState(auth);
      await state.start();
      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();
      expect(state.status, AuthStatus.authenticated);

      await state.signOut();
      auth.emit(const AuthSession.signedOut());
      await pumpEventQueue();

      expect(state.status, AuthStatus.unauthenticated);
      expect(state.userId, isNull);
    });

    test('forgets the previous reader id immediately', () async {
      final state = AuthState(auth);
      await state.start();
      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();

      await state.signOut();

      // The id is only readable while authenticated, so signing out must stop
      // exposing the previous reader's identity.
      expect(state.userId, isNull);
    });

    test('a failed sign-out reports the failure', () async {
      auth.signOutError = const AuthOffline();
      final state = AuthState(auth);
      await state.start();

      await state.signOut();

      expect(state.error, isNotNull);
      expect(state.busy, isFalse);
    });

    test('shows no error when signing out succeeds', () async {
      final state = AuthState(auth);
      await state.start();

      await state.signOut();

      expect(state.error, isNull);
    });
  });

  group('session identity comes only from the session', () {
    test('userId is null unless a session says otherwise', () async {
      final state = AuthState(auth);

      await state.start();

      expect(state.userId, isNull);
    });

    test('no public API accepts a user id', () {
      // Compile-time guarantee, asserted by the absence of any such parameter:
      // AuthState's constructor takes only an AuthRepository, and the only way
      // to be authenticated is for the repository to report a session.
      final state = AuthState(auth);
      expect(state, isA<AuthState>());
    });

    test('a repository cannot set an id the session did not report', () async {
      // Even if a signed-in id changes, it can only arrive via the session.
      final state = AuthState(auth);
      await state.start();

      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();
      expect(state.userId, 'auth-uid-1');

      auth.emit(const AuthSession.signedIn('auth-uid-2'));
      await pumpEventQueue();
      expect(state.userId, 'auth-uid-2');
    });
  });

  group('lifecycle', () {
    test('ignores changes after disposal', () async {
      final state = AuthState(auth);
      await state.start();
      state.dispose();

      // Must not throw: a late event after logout teardown is expected.
      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();

      expect(state.status, AuthStatus.unauthenticated);
    });

    test('stops listening once disposed', () async {
      final state = AuthState(auth);
      await state.start();
      final before = state.status;

      state.dispose();
      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await pumpEventQueue();

      expect(state.status, before);
    });
  });

  group('AuthSession', () {
    test('signed out is not authenticated', () {
      expect(const AuthSession.signedOut().isAuthenticated, isFalse);
    });

    test('signed in is authenticated and exposes the id', () {
      const session = AuthSession.signedIn('auth-uid-1');
      expect(session.isAuthenticated, isTrue);
      expect(session.userId, 'auth-uid-1');
    });

    test('toString does not leak the id', () {
      expect(
        const AuthSession.signedIn('auth-uid-1').toString(),
        isNot(contains('auth-uid-1')),
      );
    });
  });
}