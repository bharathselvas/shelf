import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/data/google_books/google_books_book_repository.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_settings_repository.dart';
import 'package:shelf/data/transfer/shelf_transfer_service.dart';
import 'package:shelf/domain/repositories/book_search_key.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';
import 'package:shelf/features/shelf/presentation/widgets/search_sheet.dart';

import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'helpers/sqlite3_test_bootstrap.dart';

GoogleBooksBookRepository _repo(
  Future<http.Response> Function(http.Request) handler, {
  String apiKey = '',
}) => GoogleBooksBookRepository(
  httpClient: MockClient(handler),
  apiKey: apiKey,
  retryBackoff: const [Duration.zero],
);

const _badKey =
    '{"error":{"code":400,"message":"API key not valid.",'
    '"details":[{"reason":"API_KEY_INVALID"}]}}';

void main() {
  setUpAll(ensureSqliteForTests);

  group('validateApiKey', () {
    Future<ApiKeyCheck> check(int status, [String body = '{}']) =>
        _repo((_) async => http.Response(body, status)).validateApiKey('k');

    test('maps each response', () async {
      expect(await check(200), ApiKeyCheck.valid);
      expect(await check(400, _badKey), ApiKeyCheck.invalid);
      expect(await check(403), ApiKeyCheck.notEnabled);
      expect(await check(429), ApiKeyCheck.quotaExceeded);
      expect(await check(503), ApiKeyCheck.unreachable);
    });

    test('a timeout is unreachable', () async {
      final repo = _repo((_) async => throw TimeoutException('slow'));
      expect(await repo.validateApiKey('k'), ApiKeyCheck.unreachable);
    });

    test('a bad key fails search as apiKeyRequired', () async {
      final repo = _repo((_) async => http.Response(_badKey, 400));
      await expectLater(
        repo.searchBooks('dune'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.apiKeyRequired,
          ),
        ),
      );
    });

    test('a saved key replaces the constructor key', () async {
      final sent = <String?>[];
      final repo = _repo((request) async {
        sent.add(request.url.queryParameters['key']);
        return http.Response('{}', 200);
      }, apiKey: 'seed');
      repo.userApiKey = ' mine ';
      await repo.searchBooks('dune');
      repo.userApiKey = '';
      await repo.searchBooks('dune');
      expect(sent, ['mine', 'seed']);
    });
  });

  // Run with --dart-define=GOOGLE_BOOKS_API_KEY=x to see this guard the build.
  test('a build never carries a key of its own', () async {
    String? sent = 'unset';
    final repo = GoogleBooksBookRepository(
      httpClient: MockClient((request) async {
        sent = request.url.queryParameters['key'];
        return http.Response('{}', 200);
      }),
    );
    await repo.searchBooks('dune');
    expect(sent, isNull);
  });

  group('storage', () {
    test('round-trips, deletes, and stays out of backups', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final settings = LocalSettingsRepository(db);
      final transfer = ShelfTransferService(db);
      await settings.setGoogleBooksApiKey('secret-key-1234');
      expect((await settings.getSettings()).googleBooksApiKey, isNotEmpty);

      final json = await transfer.exportJson();
      expect(json, isNot(contains('secret-key-1234')));
      await transfer.applyImport(transfer.parseImport(json));
      expect(
        (await settings.getSettings()).googleBooksApiKey,
        'secret-key-1234',
      );

      await settings.setGoogleBooksApiKey('');
      expect((await settings.getSettings()).googleBooksApiKey, isEmpty);
    });
  });

  group('Search sheet', () {
    testWidgets('adds a key from search and runs it again', (tester) async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final sent = <String?>[];
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: _repo((request) async {
          final key = request.url.queryParameters['key'];
          sent.add(key);
          return key == null
              ? http.Response('{}', 429)
              : http.Response('{}', 200);
        }),
        settingsRepository: LocalSettingsRepository(db),
        profile: MockProfileRepository.profile,
      );
      await state.init();
      await tester.pumpWidget(
        ShelfScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: SearchSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Use Google Books instead (optional)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'dune');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add API key'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'my-key-1234');
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(sent.last, 'my-key-1234');
      expect(find.text('Add API key'), findsNothing);
      expect(find.text('Use Google Books instead (optional)'), findsNothing);
    });
  });

  group('Settings screen', () {
    testWidgets('checks, saves and applies a pasted key', (tester) async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final sent = <String?>[];
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: _repo((request) async {
          final key = request.url.queryParameters['key'];
          sent.add(key);
          return key == 'good-key-9876'
              ? http.Response('{}', 200)
              : http.Response(_badKey, 400);
        }),
        settingsRepository: LocalSettingsRepository(db),
        profile: MockProfileRepository.profile,
      );
      await state.init();
      await tester.pumpWidget(
        ShelfScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Not set'), findsOneWidget);
      await tester.tap(find.text('Google Books API key'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'bad');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Key not valid'), findsOneWidget);
      expect(state.googleBooksApiKey, isEmpty);

      await tester.enterText(find.byType(TextField), 'good-key-9876');
      await tester.ensureVisible(find.text('Check'));
      await tester.tap(find.text('Check'));
      await tester.pumpAndSettle();
      expect(find.text('Key works.'), findsOneWidget);

      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('••••9876'), findsOneWidget);
      await state.searchBooks('dune');
      expect(sent.last, 'good-key-9876');
    });
  });
}
