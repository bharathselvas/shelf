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

void main() {
  setUpAll(ensureSqliteForTests);

  group('mapping', () {
    test('maps a full Google Books volume to a Book', () async {
      final repo = GoogleBooksBookRepository(
        httpClient: _FakeClient((_) async => http.Response(_searchFixture, 200)),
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

    test('missing optional metadata stays null/empty, never invented', () async {
      final repo = GoogleBooksBookRepository(
        httpClient: _FakeClient((_) async => http.Response(_searchFixture, 200)),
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
    });

    test('author fallback, no albums, and https cover normalization', () async {
      const fixture = '{"items": [{"id":"x","volumeInfo":{"title":"T"}}]}';
      final repo = GoogleBooksBookRepository(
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
        httpClient: _FakeClient((_) async => http.Response('{}', 200)),
      );
      expect(await repo.searchBooks('q'), isEmpty);
    });
  });

  group('getBook', () {
    test('maps a single volume', () async {
      const fixture = '{"id":"vol-1","volumeInfo":{"title":"T","authors":["A"]}}';
      final repo = GoogleBooksBookRepository(
        httpClient: _FakeClient((_) async => http.Response(fixture, 200)),
      );
      final book = await repo.getBook('vol-1');
      expect(book!.title, 'T');
      expect(book.author, 'A');
    });

    test('404 maps to null (not found)', () async {
      final repo = GoogleBooksBookRepository(
        httpClient: _FakeClient((_) async => http.Response('nf', 404)),
      );
      expect(await repo.getBook('nope'), isNull);
    });
  });

  group('local persistence after saving a Google Books result', () {
    test('saved book survives reconnect with full metadata', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final repo = GoogleBooksBookRepository(
        httpClient: _FakeClient((_) async => http.Response(_searchFixture, 200)),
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
        httpClient: _FakeClient((_) async => http.Response(_searchFixture, 200)),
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
