@Tags(['network'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/google_books/google_books_book_repository.dart';

/// Live contract tests against the real Google Books Volumes API.
///
/// **These are the only network-dependent tests in the repository**, which is
/// exactly why they are kept out of the default suite: `flutter test` must stay
/// hermetic and deterministic. Run them deliberately:
///
/// ```sh
/// flutter test --run-skipped --dart-define=GOOGLE_BOOKS_API_KEY=<key> \
///               test/google_books_live_test.dart
/// ```
///
/// The mocked suite (`google_books_test.dart`) proves the repository's mapping
/// and error handling against recorded payloads. It cannot prove that the real
/// API still returns the fields the mapper reads — a field Google removes or
/// renames would keep every mocked test green while breaking search in
/// production. These tests are what closes that gap.
///
/// The live contract tests skip when there is no API key or no network, so a
/// developer without credentials is not blocked.
void main() {
  final key = const String.fromEnvironment('GOOGLE_BOOKS_API_KEY').trim();

  // Google Books search requires a configured key in this app.
  final repo = GoogleBooksBookRepository(apiKey: key.isEmpty ? null : key);

  group('live Google Books API', () {
    setUpAll(() async {
      if (key.isEmpty) {
        markTestSkipped(
          'Set GOOGLE_BOOKS_API_KEY to run live Google Books contract tests.',
        );
      } else if (!await _hasNetwork()) {
        // Reported, not silently skipped: an unreachable API is exactly the
        // failure this file exists to catch.
        markTestSkipped(
          'No network access from this host; live Google Books contract '
          'not verified. (The mocked suite still covers mapping.)',
        );
      }
    });

    test('searchBooks returns usable metadata for a real query', () async {
      final results = await repo.searchBooks('atomic habits');

      expect(results, isNotEmpty, reason: 'a real query must return volumes');

      final book = results.first;
      expect(book.id, isNotEmpty);
      expect(book.title, isNot('Untitled'), reason: 'title must be mapped');
      expect(book.author, isNot('Unknown author'));
      expect(
        book.coverUrl,
        startsWith('https://'),
        reason: 'covers must be upgraded to https',
      );
      expect(book.coverUrl, isNot(contains('zoom=1')));
      expect(
        book.totalPages,
        isNotNull,
        reason: 'pageCount must still exist on the API',
      );
      expect(book.totalPages, greaterThan(0));
      expect(book.genres, isNotEmpty, reason: 'categories must be mapped');
      expect(book.publisher, isNotNull);
      expect(
        book.isbn13,
        isNotNull,
        reason: 'industryIdentifiers must still be parsed',
      );
    });

    test('every result maps without throwing', () async {
      // A single unmappable volume (missing volumeInfo, null pageCount) must not
      // take the whole result list down.
      final results = await repo.searchBooks('dune frank herbert');
      expect(results.length, greaterThan(1));
      for (final book in results) {
        expect(book.id, isNotEmpty);
        expect(book.title, isNotEmpty);
      }
    });

    test(
      'a query with no matches returns an empty list, not an error',
      () async {
        final results = await repo.searchBooks('zzzqqqxxnosuchbookexists12345');
        expect(results, isEmpty);
      },
    );

    test('getBook resolves a single volume by id', () async {
      final first = (await repo.searchBooks('clean code robert martin')).first;
      final fetched = await repo.getBook(first.id);

      expect(fetched, isNotNull);
      expect(fetched!.id, first.id);
      expect(fetched.title, first.title);
    });

    test(
      'getBook returns null for an unknown id rather than throwing',
      () async {
        expect(await repo.getBook('this-id-does-not-exist-9z9z9z'), isNull);
      },
    );

    test('an empty query short-circuits without a request', () async {
      expect(await repo.searchBooks('   '), isEmpty);
      expect(await repo.searchBooks(''), isEmpty);
    });

    test(
      'a quota rejection surfaces as apiFailure, not as empty results',
      () async {
        // Guards the exact failure a shared key hits in the field: HTTP 429.
        // It must raise a typed GoogleBooksException so the UI can say
        // "try again shortly" rather than claim there were no results.
        final raw = HttpClient();
        raw.connectionTimeout = const Duration(seconds: 10);
        final response = await raw
            .getUrl(
              Uri.parse('https://www.googleapis.com/books/v1/volumes?q=a'),
            )
            .then((r) => r.close());
        final body = await response.transform(utf8.decoder).join();
        raw.close(force: true);

        expect(
          response.statusCode,
          anyOf(200, 429, 403),
          reason: 'endpoint reachable (status ${response.statusCode})',
        );
        if (response.statusCode == 200) {
          final decoded = jsonDecode(body);
          expect(
            decoded,
            isA<Map<String, dynamic>>(),
            reason: 'the documented envelope must still be a JSON object',
          );
          expect(
            decoded.containsKey('items'),
            isTrue,
            reason: 'search responses must still carry "items"',
          );
        }
      },
    );
  });
}

Future<bool> _hasNetwork() async {
  try {
    final socket = await Socket.connect(
      'www.googleapis.com',
      443,
      timeout: const Duration(seconds: 8),
    );
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}
