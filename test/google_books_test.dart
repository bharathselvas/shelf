import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/data/google_books/google_books_book_repository.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/domain/models/reading_status.dart';

import 'helpers/sqlite3_test_bootstrap.dart';

class _FakeClient with http.BaseClient {
  _FakeClient(this.handler);

  final Future<http.Response> Function(Uri url) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await handler(request.url);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }

  @override
  void close() {}
}

const String _searchFixture = '''
{
  "kind": "books#volumes",
  "totalItems": 2,
  "items": [
    {
      "id": "vol-1",
      "volumeInfo": {
        "title": "Designing Data-Intensive Applications",
        "authors": ["Martin Kleppmann"],
        "publisher": "O'Reilly",
        "publishedDate": "2017-03-16",
        "description": "A textbook on reliable systems.",
        "pageCount": 616,
        "categories": ["Computers"],
        "language": "en",
        "industryIdentifiers": [
          {"type": "ISBN_10", "identifier": "1449373321"},
          {"type": "ISBN_13", "identifier": "9781449373320"}
        ],
        "imageLinks": {"thumbnail": "http://books.google.com/thumb1.jpg"},
        "previewLink": "https://books.google.com/preview1",
        "infoLink": "https://books.google.com/info1"
      },
      "saleInfo": {
        "saleability": "FOR_SALE",
        "listPrice": {"amount": 59.99, "currencyCode": "USD"},
        "retailPrice": {"amount": 49.99, "currencyCode": "USD"},
        "buyLink": "https://example.com/buy1"
      }
    },
    {
      "id": "vol-2",
      "volumeInfo": {
        "title": "Clean Architecture",
        "authors": ["Robert C. Martin"],
        "description": "Software craftsmanship.",
        "categories": ["Computers", "Software"]
      }
    }
  ]
}
''';

/// Keeps the hermetic suite fast without changing how *many* attempts run.
///
/// The repository's production default is two retries (`length == 2` → three
/// attempts). Collapsing this to a single zero-delay entry would silently make
/// these tests prove less than production does, so the length is mirrored and
/// asserted by 'the production default still allows two retries' below.
const _noBackoff = <Duration>[Duration.zero, Duration.zero];

void main() {
  setUpAll(ensureSqliteForTests);

  group('mapping', () {
    test('maps a full Google Books volume to a Book', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient(
          (_) async => http.Response(_searchFixture, 200),
        ),
      );
      final books = await repo.searchBooks('data systems');
      expect(books.length, 2);
      final b = books.first;
      expect(b.id, 'vol-1');
      expect(b.title, 'Designing Data-Intensive Applications');
      expect(b.author, 'Martin Kleppmann');
      expect(b.coverUrl, 'https://books.google.com/thumb1.jpg');
      expect(b.totalPages, 616);
      expect(b.synopsis, 'A textbook on reliable systems.');
      expect(b.genres, ['Computers']);
      expect(b.publisher, "O'Reilly");
      expect(b.publishedDate, '2017-03-16');
      expect(b.language, 'en');
      expect(b.isbn10, '1449373321');
      expect(b.isbn13, '9781449373320');
      expect(b.previewLink, contains('preview1'));
      expect(b.infoLink, contains('info1'));
      expect(b.saleability, 'FOR_SALE');
      expect(b.listPrice, 59.99);
      expect(b.listPriceCurrency, 'USD');
      expect(b.retailPrice, 49.99);
      expect(b.buyLink, contains('buy1'));
    });

    test('preserves Google cover zoom while upgrading HTTP to HTTPS', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient(
          (_) async => http.Response(
            '{"id":"cover","volumeInfo":{"title":"Cover",'
            '"imageLinks":{"thumbnail":"http://books.google.com/books/content?'
            'id=cover&zoom=1&imgtk=token"}}}',
            200,
          ),
        ),
      );

      final book = await repo.getBook('cover');
      expect(book!.coverUrl, startsWith('https://'));
      expect(book.coverUrl, contains('zoom=1'));
      expect(book.coverUrl, contains('imgtk=token'));
    });

    test(
      'missing optional metadata stays null/empty, never invented',
      () async {
        final repo = GoogleBooksBookRepository(
          retryBackoff: _noBackoff,
          httpClient: _FakeClient(
            (_) async => http.Response(_searchFixture, 200),
          ),
        );
        final books = await repo.searchBooks('clean');
        final b = books[1];
        expect(b.totalPages, isNull);
        expect(b.coverUrl, '');
        expect(b.synopsis, isNotNull);
        expect(b.publisher, isNull);
        expect(b.isbn13, isNull);
        expect(b.saleability, isNull);
        expect(b.listPrice, isNull);
        expect(b.buyLink, isNull);
      },
    );

    test('author fallback, no albums, and https cover normalization', () async {
      const fixture = '{"items": [{"id":"x","volumeInfo":{"title":"T"}}]}';
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response(fixture, 200)),
      );
      final books = await repo.searchBooks('t');
      expect(books.first.author, 'Unknown author');
      expect(books.first.coverUrl, '');
      expect(books.first.totalPages, isNull);
    });
  });

  group('error translation', () {
    test('empty query returns empty without a request', () async {
      var called = false;
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );
      expect(await repo.searchBooks('   '), isEmpty);
      expect(called, isFalse);
    });

    test('HTTP 500 maps to apiFailure', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response('err', 500)),
      );
      expect(
        () => repo.searchBooks('q'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.apiFailure,
          ),
        ),
      );
    });

    test('malformed JSON maps to malformed', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response('not json', 200)),
      );
      expect(
        () => repo.searchBooks('q'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.malformed,
          ),
        ),
      );
    });

    test('client exception maps to network', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          throw http.ClientException('failed');
        }),
      );
      expect(
        () => repo.searchBooks('q'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.network,
          ),
        ),
      );
    });

    test('timeout maps to timeout', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          throw TimeoutException('slow');
        }),
        timeout: const Duration(milliseconds: 50),
      );
      expect(
        () => repo.searchBooks('q'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.timeout,
          ),
        ),
      );
    });

    test('missing items key yields empty list', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response('{}', 200)),
      );
      expect(await repo.searchBooks('q'), isEmpty);
    });
  });

  group('getBook', () {
    test('maps a single volume', () async {
      const fixture =
          '{"id":"vol-1","volumeInfo":{"title":"T","authors":["A"]}}';
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response(fixture, 200)),
      );
      final book = await repo.getBook('vol-1');
      expect(book!.title, 'T');
      expect(book.author, 'A');
    });

    test('404 maps to null (not found)', () async {
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response('nf', 404)),
      );
      expect(await repo.getBook('nope'), isNull);
    });

    // Live API behaviour measured in test/google_books_live_test.dart: Google
    // answers a malformed volume id with 503 `backendFailed`, not 404.
    test(
      '503 backendFailed for a malformed id maps to null, not a throw',
      () async {
        final repo = GoogleBooksBookRepository(
          retryBackoff: _noBackoff,
          httpClient: _FakeClient(
            (_) async => http.Response(
              '{"error":{"code":503,"errors":[{"reason":"backendFailed"}]}}',
              503,
            ),
          ),
        );
        expect(await repo.getBook('a-b-c-d'), isNull);
      },
    );

    test(
      'a genuine 500 on getBook still raises, rather than vanishing',
      () async {
        // The 503 tolerance must not swallow real server faults.
        final repo = GoogleBooksBookRepository(
          retryBackoff: _noBackoff,
          httpClient: _FakeClient((_) async => http.Response('boom', 500)),
        );
        await expectLater(
          repo.getBook('vol-1'),
          throwsA(
            isA<GoogleBooksException>().having(
              (e) => e.kind,
              'kind',
              GoogleBooksErrorKind.apiFailure,
            ),
          ),
        );
      },
    );
  });

  group('503 handling is scoped, not global', () {
    test('a 503 on the search endpoint is still a reported outage', () async {
      // "No results" would be a lie during an outage, so search must not
      // swallow the failure the way getBook swallows a bad id.
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response('', 503)),
      );
      await expectLater(
        repo.searchBooks('atomic habits'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.apiFailure,
          ),
        ),
      );
    });
  });

  group('transient upstream failures are retried', () {
    test('the production default still allows two retries', () {
      // Guards the count against drift: the rest of this group assumes the
      // shipped default is three attempts in total.
      expect(GoogleBooksBookRepository().retryBackoff.length, 2);
    });

    // Motivated by measurement, not theory: ~50% of live `volumes?q=` searches
    // returned 503 backendFailed at one request every 1.5s. A search box with no
    // retry therefore failed about half the time on a healthy connection.
    test('search succeeds when a transient 503 clears on retry', () async {
      var calls = 0;
      final repo = GoogleBooksBookRepository(
        apiKey: 'test-key',
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          calls++;
          if (calls < 3) return http.Response('', 503);
          return http.Response(_searchFixture, 200);
        }),
      );

      final results = await repo.searchBooks('atomic habits');

      expect(results, isNotEmpty);
      expect(calls, 3, reason: 'two retries should cover two 503s');
    });

    test(
      'gives up after exhausting the backoff and reports the outage',
      () async {
        var calls = 0;
        final repo = GoogleBooksBookRepository(
          apiKey: 'test-key',
          retryBackoff: _noBackoff,
          httpClient: _FakeClient((_) async {
            calls++;
            return http.Response('', 503);
          }),
        );

        await expectLater(
          repo.searchBooks('atomic habits'),
          throwsA(
            isA<GoogleBooksException>()
                .having((e) => e.kind, 'kind', GoogleBooksErrorKind.apiFailure)
                .having((e) => e.statusCode, 'statusCode', 503),
          ),
        );
        expect(calls, 3, reason: 'one attempt plus two retries');
      },
    );

    test('429 quota rejection is retried, since backoff is the fix', () async {
      var calls = 0;
      final repo = GoogleBooksBookRepository(
        apiKey: 'test-key',
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          calls++;
          if (calls == 1) return http.Response('', 429);
          return http.Response(_searchFixture, 200);
        }),
      );

      expect(await repo.searchBooks('dune'), isNotEmpty);
      expect(calls, 2);
    });

    test('daily quota failure is reported without retry', () async {
      var calls = 0;
      final repo = GoogleBooksBookRepository(
        apiKey: 'test-key',
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          calls++;
          return http.Response(
            '{"error":{"code":429,"errors":[{"reason":"rateLimitExceeded"}],'
            '"details":[{"metadata":{"quota_unit":"1/d/{project}",'
            '"quota_limit":"defaultPerDayPerProject"}}]}}',
            403,
          );
        }),
      );

      await expectLater(
        repo.searchBooks('dune'),
        throwsA(
          isA<GoogleBooksException>().having(
            (e) => e.kind,
            'kind',
            GoogleBooksErrorKind.quotaExceeded,
          ),
        ),
      );
      expect(calls, 1, reason: 'daily quota exhaustion is not transient');
    });

    test('keyless 429 explains that an API key is required', () async {
      var calls = 0;
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          calls++;
          return http.Response('{"error":{"code":429}}', 429);
        }),
      );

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
      expect(calls, 1);
    });

    test('403 API configuration failure is reported clearly', () async {
      final repo = GoogleBooksBookRepository(
        apiKey: 'test-key',
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async => http.Response('{}', 403)),
      );

      await expectLater(
        repo.searchBooks('dune'),
        throwsA(
          isA<GoogleBooksException>()
              .having(
                (e) => e.kind,
                'kind',
                GoogleBooksErrorKind.apiKeyRequired,
              )
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
    });

    test('a 404 is not retried, because the answer will not change', () async {
      var calls = 0;
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          calls++;
          return http.Response('{"error":{"code":404}}', 404);
        }),
      );

      expect(await repo.getBook('ZZZZZZZZZZZZ'), isNull);
      expect(calls, 1, reason: 'retrying a 404 only delays the honest answer');
    });

    test('a dropped connection is retried', () async {
      var calls = 0;
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((_) async {
          calls++;
          if (calls == 1) throw http.ClientException('connection reset');
          return http.Response(_searchFixture, 200);
        }),
      );

      expect(await repo.searchBooks('clean code'), isNotEmpty);
      expect(calls, 2);
    });

    test('the api key is sent on every retry attempt', () async {
      final keys = <String?>[];
      final repo = GoogleBooksBookRepository(
        apiKey: 'test-key',
        retryBackoff: _noBackoff,
        httpClient: _FakeClient((uri) async {
          keys.add(uri.queryParameters['key']);
          if (keys.length < 2) return http.Response('', 503);
          return http.Response(_searchFixture, 200);
        }),
      );

      await repo.searchBooks('dune');
      expect(keys, [
        'test-key',
        'test-key',
      ], reason: 'a retry must not silently drop credentials');
    });
  });

  group('local persistence after saving a Google Books result', () {
    test('saved book survives reconnect with full metadata', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient(
          (_) async => http.Response(_searchFixture, 200),
        ),
      );
      final books = await repo.searchBooks('data');
      final shelf = LocalShelfRepository(db);
      expect(await shelf.addBook(books.first), isTrue);

      // Simulate "offline forever after": a fresh repository against the
      // same database returns the saved metadata without any HTTP.
      final entries = await shelf.getShelf();
      expect(entries.length, 1);
      expect(entries.first.id, 'vol-1');
      expect(entries.first.title, 'Designing Data-Intensive Applications');
      expect(entries.first.totalPages, 616);
      expect(entries.first.synopsis, 'A textbook on reliable systems.');
      expect(entries.first.isbn13, '9781449373320');
      expect(entries.first.saleability, 'FOR_SALE');
      expect(entries.first.buyLink, contains('buy1'));
    });

    test('duplicate add keeps original, progress untouched', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final repo = GoogleBooksBookRepository(
        retryBackoff: _noBackoff,
        httpClient: _FakeClient(
          (_) async => http.Response(_searchFixture, 200),
        ),
      );
      final books = await repo.searchBooks('data');
      final shelf = LocalShelfRepository(db);
      await shelf.addBook(books.first);
      await shelf.updateStatus('vol-1', ReadingStatus.reading);
      await shelf.updateProgress('vol-1', 120);

      // The same Google Books result encountered again:
      expect(await shelf.addBook(books.first), isFalse);
      final entry = await shelf.getEntry('vol-1');
      expect(entry!.status, ReadingStatus.reading);
      expect(entry.currentPage, 120);
    });
  });
}
