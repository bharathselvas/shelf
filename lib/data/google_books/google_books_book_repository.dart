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
  malformed,
  notFound,
}

/// A provider failure with a stable kind and a user-safe message.
class GoogleBooksException implements Exception {
  const GoogleBooksException(this.kind, this.message);

  final GoogleBooksErrorKind kind;
  final String message;

  @override
  String toString() => 'GoogleBooksException($kind): $message';
}

/// A [BookRepository] backed by the Google Books Volumes API.
///
/// This is integration layer only: it retrieves and normalizes external
/// metadata. It never touches SQLite, [AuthState], [ShelfState] or widgets.
///
/// Endpoints:
/// * `GET https://www.googleapis.com/books/v1/volumes?q=...&maxResults=20`
///   for [searchBooks]
/// * `GET https://www.googleapis.com/books/v1/volumes/{id}` for [getBook]
///
/// An API key is optional for these operations (low-quota keyless access
/// works); when provided via `--dart-define=GOOGLE_BOOKS_API_KEY=...` it is
/// appended to each request. Nothing is hardcoded, and an empty query simply
/// returns an empty list (there is no full catalogue concept here).
class GoogleBooksBookRepository implements BookRepository {
  GoogleBooksBookRepository({
    http.Client? httpClient,
    String? apiKey,
    this.timeout = const Duration(seconds: 15),
  }) : _client = httpClient ?? http.Client(),
       _apiKey = apiKey ?? const String.fromEnvironment('GOOGLE_BOOKS_API_KEY');

  final http.Client _client;
  final String _apiKey;
  final Duration timeout;

  static const _base = 'https://www.googleapis.com/books/v1/volumes';

  @override
  Future<List<Book>> searchBooks(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    final uri = Uri.parse(_base).replace(
      queryParameters: {'q': q, 'maxResults': '20'},
    );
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

  Future<http.Response> _get(Uri uri) async {
    final effective = _apiKey.isNotEmpty
        ? uri.replace(queryParameters: {...uri.queryParameters, 'key': _apiKey})
        : uri;
    try {
      return await _client.get(effective).timeout(timeout);
    } on TimeoutException {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.timeout,
        'The request timed out.',
      );
    } on http.ClientException catch (_) {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.network,
        'No internet connection, or the service is unreachable.',
      );
    } on Object catch (e) {
      // SocketException, OSError, HandshakeException etc.
      if (e is Error) rethrow;
      throw const GoogleBooksException(
        GoogleBooksErrorKind.network,
        'No internet connection, or the service is unreachable.',
      );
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
      throw GoogleBooksException(
        GoogleBooksErrorKind.apiFailure,
        'Google Books request failed (HTTP ${response.statusCode}).',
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
    if (response.statusCode == 404) {
      throw const GoogleBooksException(
        GoogleBooksErrorKind.notFound,
        'Book not found.',
      );
    }
    if (response.statusCode != 200) {
      throw GoogleBooksException(
        GoogleBooksErrorKind.apiFailure,
        'Google Books request failed (HTTP ${response.statusCode}).',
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
      listPriceCurrency: (sale?['listPrice'] as Map?)?['currencyCode'] as String?,
      retailPrice: ((sale?['retailPrice'] as Map?)?['amount'] as num?)?.toDouble(),
      retailPriceCurrency: (sale?['retailPrice'] as Map?)?['currencyCode'] as String?,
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
