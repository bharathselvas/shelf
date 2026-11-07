import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/book.dart';
import '../../domain/repositories/book_repository.dart';

/// Failure categories for the Google Books provider.
///
/// Kept deliberately small; the UI translates each into a readable message.
enum GoogleBooksErrorKind {
  invalidQuery,
  network,
  timeout,
  apiFailure,
  apiKeyRequired,
  quotaExceeded,
  malformed,
  notFound,
}

/// A provider failure with a stable kind and a user-safe message.
class GoogleBooksException implements Exception {
  const GoogleBooksException(this.kind, this.message, {this.statusCode});

  final GoogleBooksErrorKind kind;
  final String message;

  /// The HTTP status that produced this failure, when there was one.
  ///
  /// Carried explicitly so retry decisions are made on the real status rather
  /// than on a substring of a human-readable message.
  final int? statusCode;

  @override
  String toString() =>
      'GoogleBooksException($kind, HTTP $statusCode): $message';
}

/// A [BookRepository] backed by the Google Books Volumes API.
///
/// This is integration layer only: it retrieves and normalizes external
/// metadata. It never touches SQLite, [ShelfState] or widgets.
///
/// Endpoints:
/// * `GET https://www.googleapis.com/books/v1/volumes?q=...&maxResults=20`
///   for [searchBooks]
/// * `GET https://www.googleapis.com/books/v1/volumes/{id}` for [getBook]
///
/// Configure `GOOGLE_BOOKS_API_KEY` via `--dart-define` for reliable search.
/// The key is appended to each request and is never hardcoded. An empty query
/// simply returns an empty list (there is no full catalogue concept here).
class GoogleBooksBookRepository implements BookRepository {
  GoogleBooksBookRepository({
    http.Client? httpClient,
    String? apiKey,
    this.timeout = const Duration(seconds: 15),
    this.retryBackoff = const [
      Duration(milliseconds: 250),
      Duration(milliseconds: 750),
    ],
  }) : _client = httpClient ?? http.Client(),
       _apiKey =
           (apiKey ?? const String.fromEnvironment('GOOGLE_BOOKS_API_KEY'))
               .trim();

  final http.Client _client;
  final String _apiKey;
  final Duration timeout;

  /// Backoff before each retry, so `length` is the number of extra attempts.
  ///
  /// The default is short on purpose: this backs a live search box, so waiting
  /// many seconds would be worse than failing. Tests pass `[Duration.zero]`
  /// to keep the suite fast.
  final List<Duration> retryBackoff;

  static const _base = 'https://www.googleapis.com/books/v1/volumes';

  @override
  Future<List<Book>> searchBooks(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    final uri = Uri.parse(_base)
        .replace(queryParameters: {'q': q, 'maxResults': '20'});
    final response = await _get(uri);
    final items = _decodeItems(response);
    return items.map(_mapVolume).toList();
  }

  @override
  Future<Book?> getBook(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return null;
    try {
      final uri = Uri.parse('$_base/${Uri.encodeComponent(trimmed)}');
      final response = await _get(uri);
      final map = _decodeVolume(response);
      return _mapVolume(map);
    } on GoogleBooksException catch (e) {
      if (e.kind == GoogleBooksErrorKind.notFound) return null;
      rethrow;
    }
  }

  /// Google Books has no catalogue concept; the Shelf uses Google Books for
  /// discovery (search), while locally saved books are listed via
  /// [LocalBookRepository]/[LocalShelfRepository].
  @override
  Future<List<Book>> getCatalogue() async => const [];

  // ------------------------------------------------------------ HTTP

  /// Responses worth a second attempt.
  ///
  /// `503 backendFailed` is not hypothetical: measured against the live API at
  /// one request every 1.5s, roughly **half** of all `volumes?q=` searches
  /// returned it, with valid results on the very next attempt. Without a retry
  /// the search box would fail about half the time on a healthy connection.
  ///
  /// `5xx` and short-lived keyed `429`s are retried. Daily quota exhaustion and
  /// keyless `429`s are configuration limits, not transient network failures.
  static bool _isDailyQuotaExceeded(http.Response response) {
    if (response.statusCode != 403 && response.statusCode != 429) return false;

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['error'] is! Map) return false;
      final error = (decoded['error'] as Map).cast<String, dynamic>();
      final errors = error['errors'];
      if (errors is List &&
          errors.whereType<Map>().any(
            (entry) =>
                entry['reason'] == 'dailyLimitExceeded' ||
                entry['reason'] == 'quotaExceeded',
          )) {
        return true;
      }

      final details = error['details'];
      if (details is! List) return false;
      for (final detail in details.whereType<Map>()) {
        final metadata = detail['metadata'];
        if (metadata is! Map) continue;
        final quotaUnit = metadata['quota_unit']?.toString() ?? '';
        final quotaLimit = metadata['quota_limit']?.toString() ?? '';
        if (quotaUnit.contains('/d/') ||
            quotaLimit.toLowerCase().contains('perday')) {
          return true;
        }
      }
    } on FormatException {
      return false;
    }
    return false;
  }

  bool _isTransient(http.Response response) =>
      (response.statusCode >= 500 && response.statusCode <= 599) ||
      (response.statusCode == 429 &&
          !_isDailyQuotaExceeded(response) &&
          _apiKey.isNotEmpty);

  Future<http.Response> _get(Uri uri) async {
    final effective = _apiKey.isNotEmpty
        ? uri.replace(queryParameters: {...uri.queryParameters, 'key': _apiKey})
        : uri;

    var attempt = 0;
    while (true) {
      try {
        final response = await _client.get(effective).timeout(timeout);
        if (!_isTransient(response) || attempt >= retryBackoff.length) {
          return response;
        }
      } on TimeoutException {
        // A timeout is usually the network, not Google; one retry is cheap and
        // turns the most common mobile failure into a non-event.
        if (attempt >= retryBackoff.length) {
          throw const GoogleBooksException(
            GoogleBooksErrorKind.timeout,
            'The request timed out.',
            statusCode: null,
          );
        }
      } on http.ClientException catch (_) {
        if (attempt >= retryBackoff.length) {
          throw const GoogleBooksException(
            GoogleBooksErrorKind.network,
            'No internet connection, or the service is unreachable.',
          );
        }
      } on Object catch (e) {
        // SocketException, OSError, HandshakeException etc.
        if (e is Error) rethrow;
        if (attempt >= retryBackoff.length) {
          throw const GoogleBooksException(
            GoogleBooksErrorKind.network,
            'No internet connection, or the service is unreachable.',
          );
        }
      }

      await Future<void>.delayed(retryBackoff[attempt]);
      attempt++;
    }
  }

  // ----------------------------------------------------------- decode

  List<Map<String, dynamic>> _decodeItems(http.Response response) {
    if (response.statusCode == 404) {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.notFound,
        'No such volume.',
      );
    }
    if (response.statusCode != 200) {
      if (_apiKey.isEmpty &&
          (response.statusCode == 403 || response.statusCode == 429)) {
        throw GoogleBooksException(
          GoogleBooksErrorKind.apiKeyRequired,
          'Google Books API key is missing or invalid, or the Books API is '
          'not enabled.',
          statusCode: response.statusCode,
        );
      }
      if (_isDailyQuotaExceeded(response)) {
        throw GoogleBooksException(
          GoogleBooksErrorKind.quotaExceeded,
          'Google Books search quota is exhausted.',
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode == 403) {
        throw GoogleBooksException(
          GoogleBooksErrorKind.apiKeyRequired,
          'Google Books API key is missing or invalid, or the Books API is '
          'not enabled.',
          statusCode: response.statusCode,
        );
      }
      throw GoogleBooksException(
        GoogleBooksErrorKind.apiFailure,
        'Google Books request failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['items'] == null) return const [];
      final items = decoded['items'];
      if (items is! List) {
        throw const GoogleBooksException(
          GoogleBooksErrorKind.malformed,
          'Unexpected response from Google Books.',
        );
      }
      return items
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    } on FormatException {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.malformed,
        'Google Books returned unreadable data.',
      );
    }
  }

  Map<String, dynamic> _decodeVolume(http.Response response) {
    // Measured against the live API (regression-locked by
    // `test/google_books_live_test.dart`):
    //
    // * a **valid** volume id always returns 200;
    // * a **well-formed but unknown** id (`ZZZZZZZZZZZZ`) returns **404**
    //   `reason: notFound`;
    // * a **malformed** id (`abc`, `a-b-c-d`, `0` — anything outside Google's
    //   uppercase-alphanumeric volume-id shape) returns **503**
    //   `reason: backendFailed`, reliably and on every retry.
    //
    // Google reports "I cannot parse this id" as a *server* error. Left as a
    // generic apiFailure it escapes `getBook`, whose signature promises
    // `Future<Book?>` — so one unparseable id in a shelf or an import would
    // surface as a hard failure instead of a missing book.
    //
    // Scoped deliberately to this single-volume endpoint, and to 503 only: a
    // real outage still surfaces as [GoogleBooksErrorKind.apiFailure], and a
    // 503 on the **search** endpoint is never treated as "no results".
    if (response.statusCode == 404 || response.statusCode == 503) {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.notFound,
        'Book not found.',
      );
    }
    if (response.statusCode != 200) {
      if (_apiKey.isEmpty &&
          (response.statusCode == 403 || response.statusCode == 429)) {
        throw GoogleBooksException(
          GoogleBooksErrorKind.apiKeyRequired,
          'Google Books API key is missing or invalid, or the Books API is '
          'not enabled.',
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode == 403) {
        throw GoogleBooksException(
          GoogleBooksErrorKind.apiKeyRequired,
          'Google Books API key is missing or invalid, or the Books API is '
          'not enabled.',
          statusCode: response.statusCode,
        );
      }
      if (_isDailyQuotaExceeded(response)) {
        throw GoogleBooksException(
          GoogleBooksErrorKind.quotaExceeded,
          'Google Books search quota is exhausted.',
          statusCode: response.statusCode,
        );
      }
      throw GoogleBooksException(
        GoogleBooksErrorKind.apiFailure,
        'Google Books request failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const GoogleBooksException(
          GoogleBooksErrorKind.malformed,
          'Unexpected response from Google Books.',
        );
      }
      return decoded.cast<String, dynamic>();
    } on FormatException {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.malformed,
        'Google Books returned unreadable data.',
      );
    }
  }

  // ----------------------------------------------------------- mapping

  Book _mapVolume(Map<String, dynamic> item) {
    final info = item['volumeInfo'];
    final volumeInfo = info is Map ? info.cast<String, dynamic>() : null;
    final saleInfo = item['saleInfo'];
    final sale = saleInfo is Map ? saleInfo.cast<String, dynamic>() : null;

    var author = '';
    if (volumeInfo != null) {
      final authors = volumeInfo['authors'];
      if (authors is List && authors.isNotEmpty) {
        author = authors.whereType<String>().join(', ');
      }
    }

    String coverUrl;
    final imageLinks = volumeInfo?['imageLinks'];
    if (imageLinks is Map) {
      coverUrl =
          (imageLinks['thumbnail'] as String?) ??
          (imageLinks['smallThumbnail'] as String?) ??
          '';
      // Google Books serves these over http at a low zoom; upgrade to
      // https and zoom=2 so covers stay reasonably sharp on device.
      if (coverUrl.startsWith('http://')) {
        coverUrl = coverUrl.replaceFirst('http://', 'https://');
      }
      if (coverUrl.contains('zoom=')) {
        coverUrl = coverUrl.replaceAll(RegExp(r'zoom=\d'), 'zoom=2');
      } else if (coverUrl.isNotEmpty && coverUrl.contains('?')) {
        coverUrl = '$coverUrl&zoom=2';
      }
    } else {
      coverUrl = '';
    }

    final genres = <String>[];
    final categories = volumeInfo?['categories'];
    if (categories is List) {
      genres.addAll(categories.whereType<String>());
    }

    final isbn10 = _isbn(volumeInfo, 'ISBN_10');
    final isbn13 = _isbn(volumeInfo, 'ISBN_13');

    return Book(
      id: item['id'] as String,
      title: (volumeInfo?['title'] as String?) ?? 'Untitled',
      author: author.isEmpty ? 'Unknown author' : author,
      coverUrl: coverUrl,
      synopsis: volumeInfo?['description'] as String?,
      genres: genres,
      totalPages: volumeInfo?['pageCount'] as int?,
      publisher: volumeInfo?['publisher'] as String?,
      publishedDate: volumeInfo?['publishedDate'] as String?,
      language: volumeInfo?['language'] as String?,
      isbn10: isbn10,
      isbn13: isbn13,
      previewLink: volumeInfo?['previewLink'] as String?,
      infoLink: volumeInfo?['infoLink'] as String?,
      saleability: sale?['saleability'] as String?,
      listPrice: ((sale?['listPrice'] as Map?)?['amount'] as num?)?.toDouble(),
      listPriceCurrency:
          (sale?['listPrice'] as Map?)?['currencyCode'] as String?,
      retailPrice: ((sale?['retailPrice'] as Map?)?['amount'] as num?)
          ?.toDouble(),
      retailPriceCurrency:
          (sale?['retailPrice'] as Map?)?['currencyCode'] as String?,
      buyLink: sale?['buyLink'] as String?,
    );
  }

  String? _isbn(Map<String, dynamic>? volumeInfo, String type) {
    final identifiers = volumeInfo?['industryIdentifiers'];
    if (identifiers is! List) return null;
    for (final entry in identifiers) {
      if (entry is Map && entry['type'] == type) {
        return entry['identifier'] as String?;
      }
    }
    return null;
  }
}
