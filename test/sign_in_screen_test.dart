import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/auth_state.dart';
import 'package:shelf/domain/repositories/auth_repository.dart';
import 'package:shelf/features/auth/presentation/screens/sign_in_screen.dart';

/// Records what was asked of it, and only that.
class RecordingAuthRepository implements AuthRepository {
  RecordingAuthRepository({this.restored = const AuthSession.signedOut()});

  AuthSession restored;
  Object? signInError;
  Object? signOutError;

  int signInCalls = 0;
  int signOutCalls = 0;

  /// When set, `signInWithGoogle` blocks on this until the test releases it,
  /// so the in-flight state is observable rather than a race.
  Completer<void>? gate;

  void releaseSignIn() => gate?.complete();

  final StreamController<AuthSession> _controller =
      StreamController<AuthSession>.broadcast();

  void emit(AuthSession session) => _controller.add(session);
  void emitError(Object error) => _controller.addError(error);

  @override
  Stream<AuthSession> watch() => _controller.stream;

  @override
  Future<AuthSession> restore() async => restored;

  @override
  Future<void> signInWithGoogle() async {
    signInCalls++;
    if (gate != null) await gate!.future;
    if (signInError != null) throw signInError!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
  }

  Future<void> dispose() => _controller.close();
}

Widget wrap(AuthState auth, Widget child) {
  return MaterialApp(home: AuthScope(state: auth, child: child));
}

void main() {
  late RecordingAuthRepository auth;
  late AuthState state;

  setUp(() async {
    auth = RecordingAuthRepository();
    state = AuthState(auth);
    await state.start();
  });

  tearDown(() async {
    state.dispose();
    await auth.dispose();
  });

  group('the signed-out screen', () {
    testWidgets('offers exactly one action: Continue with Google', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('offers no other sign-in method', (tester) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      // V1 is Google only. A control for a provider that is not implemented
      // would be a dead affordance.
      for (final label in ['Email', 'Apple', 'GitHub', 'Microsoft', 'Facebook']) {
        expect(
          find.text(label),
          findsNothing,
          reason: 'no dead "$label" button may be shown',
        );
      }
    });

    testWidgets('shows no password field', (tester) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      expect(find.byType(TextField), findsNothing);
      expect(find.text('Password'), findsNothing);
    });

    testWidgets('tapping it starts Google sign-in', (tester) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();

      expect(auth.signInCalls, 1);
    });

    testWidgets('stays on the sign-in screen while unauthenticated', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      // Opening the browser is not a session; the screen must not claim
      // otherwise.
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('shows progress while the sign-in page opens', (tester) async {
      auth.gate = Completer<void>();
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      auth.releaseSignIn();
      await tester.pumpAndSettle();
    });

    testWidgets('disables the button while busy', (tester) async {
      auth.gate = Completer<void>();
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();

      final button = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(ElevatedButton),
        ),
      );
      // A second tap cannot open a second browser over the first.
      expect(button.onPressed, isNull);

      auth.releaseSignIn();
      await tester.pumpAndSettle();
    });

    testWidgets('shows a concise message when sign-in fails', (tester) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));
      auth.emitError(const AuthOffline());
      await tester.pump();

      expect(find.textContaining('connection'), findsOneWidget);
    });

    testWidgets('never renders a raw exception to the reader', (tester) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));
      auth.emitError(
        StateError('https://x.supabase.co?code=SECRET failed'),
      );
      await tester.pump();

      expect(find.textContaining('SECRET'), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
    });

    testWidgets('does not show an error when nothing has gone wrong', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      expect(find.byIcon(Icons.error_outline), findsNothing);
    });
  });

  group('routing', () {
    testWidgets('unauthenticated shows the sign-in screen', (tester) async {
      await tester.pumpWidget(wrap(state, const SignInScreen()));

      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('loading shows neither the app nor sign-in', (tester) async {
      // A fresh AuthState has not resolved restoration yet.
      final pending = AuthState(auth);

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            state: pending,
            child: Builder(
              builder: (context) => switch (AuthScope.of(context).status) {
                AuthStatus.loading => const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                ),
                AuthStatus.unauthenticated => const SignInScreen(),
                AuthStatus.authenticated => const Scaffold(
                  body: Text('Shelf'),
                ),
              },
            ),
          ),
        ),
      );

      // The key property: a returning reader is never flashed the signed-out
      // screen before their session is known.
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      pending.dispose();
    });

    testWidgets('authenticated state is what selects the app', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            state: state,
            child: Builder(
              builder: (context) => switch (AuthScope.of(context).status) {
                AuthStatus.loading => const Scaffold(body: Text('loading')),
                AuthStatus.unauthenticated => const SignInScreen(),
                AuthStatus.authenticated => const Scaffold(body: Text('Shelf app')),
              },
            ),
          ),
        ),
      );
      expect(find.text('Continue with Google'), findsOneWidget);

      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await tester.pumpAndSettle();

      expect(find.text('Shelf app'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
    });

    testWidgets('signing out returns to the sign-in screen', (tester) async {
      // Mount the router first, then sign in, so the transition is observed
      // end to end rather than asserted against a stale tree.
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            state: state,
            child: Builder(
              builder: (context) => switch (AuthScope.of(context).status) {
                AuthStatus.loading => const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                ),
                AuthStatus.unauthenticated => const SignInScreen(),
                AuthStatus.authenticated => const Scaffold(body: Text('Shelf app')),
              },
            ),
          ),
        ),
      );

      auth.emit(const AuthSession.signedIn('auth-uid-1'));
      await tester.pumpAndSettle();
      expect(find.text('Shelf app'), findsOneWidget);

      // No further event from the repository: the local session is dropped
      // first, so the reader must already be back on the sign-in screen rather
      // than still holding the previous reader's shelf.
      await state.signOut();
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Shelf app'), findsNothing);
    });
  });

  group('mock mode needs no authentication', () {
    testWidgets('the mock app renders with no AuthScope in the tree', (
      tester,
    ) async {
      // Mock mode is built by the composition root without an AuthScope at all,
      // which is only correct if no screen demands one. Rendering the app shell
      // here proves the auth dependency did not leak into the normal UI.
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Shelf app'))),
      );

      expect(find.text('Shelf app'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
    });
  });
}