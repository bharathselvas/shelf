import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/data/book_search_repository.dart';
import 'package:shelf/data/google_books/google_books_book_repository.dart';
import 'package:shelf/data/open_library/open_library_book_repository.dart';
import 'package:shelf/features/shelf/presentation/widgets/search_sheet.dart';

import 'test_state.dart';

/// Trimmed from a real answer to `q=the alchemist`.
const _alchemist = {
  'key': '/works/OL796465W',
  'title': 'O Alquimista',
  'author_name': ['Paulo Coelho'],
  'first_publish_year': 1988,
  'cover_i': 7414780,
  'number_of_pages_median': 197,
  'subject': ['foster homes', 'Fiction', 'Fantasy fiction', 'series:x'],
  'editions': {
    'docs': [
      {
        'title': 'The Alchemist',
        'isbn': ['9780061122415', '0061122416'],
        'publisher': ['HarperOne'],
        'publish_date': ['2006'],
        'language': ['eng'],
      },
    ],
  },
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

OpenLibraryBookRepository _repo(
  Future<http.Response> Function(http.Request) handler,
) => OpenLibraryBookRepository(
  httpClient: MockClient(handler),
  retryDelay: Duration.zero,
);

void main() {
  Matcher failsWith(String text, {bool canRetry = true}) => throwsA(
    isA<OpenLibraryException>()
        .having((e) => e.message, 'message', contains(text))
        .having((e) => e.canRetry, 'canRetry', canRetry),
  );

  test('maps a result, using the edition that fits the search', () async {
    late http.Request sent;
    final repo = _repo((request) async {
      sent = request;
      return _json({
        'docs': [_alchemist],
      });
    });
    final book = (await repo.searchBooks(' the alchemist ')).single;

    expect(sent.url.host, 'openlibrary.org');
    expect(sent.url.queryParameters['q'], 'the alchemist');
    expect(sent.headers['User-Agent'], startsWith('Shelf'));
    expect(book.id, 'OL796465W');
    expect(book.title, 'The Alchemist');
    expect(book.author, 'Paulo Coelho');
    expect(book.totalPages, 197);
    expect(book.coverUrl, 'https://covers.openlibrary.org/b/id/7414780-L.jpg');
    expect(book.isbn13, '9780061122415');
    expect(book.isbn10, '0061122416');
    expect(book.publisher, 'HarperOne');
    expect(book.publishedDate, '2006');
    expect(book.genres, ['Fiction', 'Fantasy'], reason: 'known genres only');
    expect(book.infoLink, 'https://openlibrary.org/works/OL796465W');
  });

  test('never invents what Open Library leaves out', () async {
    final repo = _repo(
      (_) async => _json({
        'docs': [
          {'key': '/works/OL1W', 'title': 'பொன்னியின் செல்வன்'},
          {'title': 'No id'},
        ],
      }),
    );
    final book = (await repo.searchBooks('ponniyin')).single;
    expect(book.title, 'பொன்னியின் செல்வன்');
    expect(book.author, 'Unknown author');
    expect(book.totalPages, isNull);
    expect(book.coverUrl, isEmpty);
    expect(book.genres, isEmpty);
  });

  test('a short search is refused without asking the server', () async {
    final repo = _repo((_) async => fail('should not be called'));
    expect(await repo.searchBooks('  '), isEmpty);
    await expectLater(
      repo.searchBooks('it'),
      failsWith('at least 3 letters', canRetry: false),
    );
  });

  test('failures are errors, never an empty result', () async {
    await expectLater(
      _repo((_) async => _json({}, 429)).searchBooks('dune'),
      failsWith('Too many searches'),
    );
    await expectLater(
      _repo((_) async => _json({}, 503)).searchBooks('dune'),
      failsWith('unavailable'),
    );
    await expectLater(
      _repo((_) async => http.Response('<html>', 200)).searchBooks('dune'),
      failsWith('unexpected'),
    );
    await expectLater(
      _repo((_) async => throw http.ClientException('off')).searchBooks('dune'),
      failsWith('No internet'),
    );
    await expectLater(
      _repo((_) async => throw TimeoutException('slow')).searchBooks('dune'),
      failsWith('timed out'),
    );
  });

  test('one server hiccup is retried', () async {
    var calls = 0;
    final repo = _repo(
      (_) async => ++calls == 1
          ? _json({}, 503)
          : _json({
              'docs': [_alchemist],
            }),
    );
    expect(await repo.searchBooks('alchemist'), hasLength(1));
    expect(calls, 2);
  });

  test('looks one book up by its id', () async {
    final asked = <String?>[];
    final repo = _repo((request) async {
      asked.add(request.url.queryParameters['q']);
      return _json({
        'docs': [_alchemist],
      });
    });
    expect((await repo.getBook('OL796465W'))!.totalPages, 197);
    expect(await repo.getBook('zyTCAlFPjgYC'), isNull);
    expect(asked, ['key:/works/OL796465W']);
  });

  test('a key switches search to Google; lookups follow the book', () async {
    final hosts = <String>[];
    Future<http.Response> answer(http.Request request) async {
      hosts.add(request.url.host);
      return _json({'docs': <Object>[], 'id': 'vol', 'volumeInfo': {}});
    }

    final repo = BookSearchRepository(
      google: GoogleBooksBookRepository(httpClient: MockClient(answer)),
      openLibrary: _repo(answer),
    );
    const open = 'openlibrary.org';
    const google = 'www.googleapis.com';

    await repo.searchBooks('dune');
    repo.userApiKey = 'my-key';
    await repo.searchBooks('dune');
    await repo.getBook('OL1W');
    repo.userApiKey = ' ';
    await repo.searchBooks('dune');
    await repo.getBook('zyTCAlFPjgYC');
    expect(hosts, [open, google, open, open, google]);
  });

  testWidgets('the search sheet finds books with no key', (tester) async {
    final state = testMocks(
      bookRepository: BookSearchRepository(
        openLibrary: _repo(
          (_) async => _json({
            'docs': [
              {..._alchemist, 'cover_i': null},
            ],
          }),
        ),
      ),
    );
    await state.init();
    await tester.pumpWidget(
      ShelfScope(
        state: state,
        child: const MaterialApp(home: Scaffold(body: SearchSheet())),
      ),
    );
    await tester.enterText(find.byType(TextField), 'it');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Type at least 3 letters to search.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    await tester.enterText(find.byType(TextField), 'the alchemist');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('The Alchemist'), findsOneWidget);
    expect(find.text('Add to Shelf'), findsOneWidget);
    expect(find.text('Add API key'), findsNothing);
  });
}
