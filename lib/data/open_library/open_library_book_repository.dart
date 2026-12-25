import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/book.dart';
import '../../domain/repositories/book_repository.dart';

/// A failed Open Library request, with a sentence the reader can act on.
class OpenLibraryException implements Exception {
  const OpenLibraryException(this.message, {this.canRetry = true});

  final String message;

  /// Whether repeating the same search could work.
  final bool canRetry;

  @override
  String toString() => 'OpenLibraryException: $message';
}

/// A [BookRepository] backed by Open Library, a free and open book catalogue
/// that needs no account or key.
///
/// Its usage rules ask apps to search only on a person's behalf and to name
/// themselves, so there is no bulk fetching here and every request carries
/// [_userAgent].
class OpenLibraryBookRepository implements BookRepository {
  OpenLibraryBookRepository({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
    this.retryDelay = const Duration(seconds: 1),
  }) : _client = httpClient ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  /// Wait before the single retry. Open Library allows one request a second.
  final Duration retryDelay;

  static const _host = 'openlibrary.org';
  static const _userAgent = 'Shelf (open-source reading tracker for Android)';

  /// Open Library refuses shorter searches.
  static const minQueryLength = 3;

  static const _fields =
      'key,title,author_name,first_publish_year,cover_i,'
      'number_of_pages_median,subject,editions,editions.title,editions.isbn,'
      'editions.publisher,editions.publish_date,editions.language,'
      'editions.cover_i';

  /// Whether [id] names an Open Library work, such as `OL17930368W`.
  static bool ownsId(String id) => RegExp(r'^OL\d+W$').hasMatch(id);

  @override
  Future<List<Book>> getCatalogue() async => const [];

  @override
  Future<List<Book>> searchBooks(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    if (q.length < minQueryLength) {
      throw const OpenLibraryException(
        'Type at least $minQueryLength letters to search.',
        canRetry: false,
      );
    }
    return _search(q, limit: 20);
  }

  @override
  Future<Book?> getBook(String id) async {
    final trimmed = id.trim();
    if (!ownsId(trimmed)) return null;
    final found = await _search('key:/works/$trimmed', limit: 1);
    return found.isEmpty ? null : found.first;
  }

  Future<List<Book>> _search(String q, {required int limit}) async {
    final response = await _get(
      Uri.https(_host, '/search.json', {
        'q': q,
        'limit': '$limit',
        'fields': _fields,
      }),
    );
    if (response.statusCode == 429) {
      throw const OpenLibraryException(
        'Too many searches at once. Wait a moment and try again.',
      );
    }
    if (response.statusCode != 200) {
      throw const OpenLibraryException(
        'Open Library is unavailable right now. Try again shortly.',
      );
    }
    try {
      final docs = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['docs'];
      return [
        for (final doc in docs as List)
          ?_mapDoc((doc as Map).cast<String, dynamic>()),
      ];
    } on Object {
      throw const OpenLibraryException(
        'Open Library sent an unexpected answer. Try again shortly.',
      );
    }
  }

  Future<http.Response> _get(Uri uri) async {
    for (var attempt = 0; ; attempt++) {
      final last = attempt == 1;
      try {
        final response = await _client
            .get(uri, headers: const {'User-Agent': _userAgent})
            .timeout(timeout);
        if (last || response.statusCode < 500) return response;
      } on TimeoutException {
        if (last) {
          throw const OpenLibraryException('The search timed out. Try again.');
        }
      } on Exception {
        // ClientException, SocketException, HandshakeException and so on.
        if (last) {
          throw const OpenLibraryException(
            'No internet connection. You can still browse your saved books.',
          );
        }
      }
      await Future<void>.delayed(retryDelay);
    }
  }

  /// Null for an entry without a usable id.
  static Book? _mapDoc(Map<String, dynamic> doc) {
    final id = (doc['key'] as String? ?? '').split('/').last;
    if (!ownsId(id)) return null;

    // A work gathers every edition of a book; `editions` holds the one that
    // best fits the search. Its title is in the language the reader typed:
    // "The Alchemist" rather than "O Alquimista".
    final editions = (doc['editions'] as Map?)?['docs'];
    final edition = editions is List && editions.isNotEmpty
        ? (editions.first as Map).cast<String, dynamic>()
        : const <String, dynamic>{};

    final authors = _strings(doc['author_name']).join(', ');
    final cover = edition['cover_i'] ?? doc['cover_i'];
    final pages = doc['number_of_pages_median'] as int?;
    final isbns = _strings(edition['isbn']);
    return Book(
      id: id,
      title:
          (edition['title'] as String?) ??
          (doc['title'] as String?) ??
          'Untitled',
      author: authors.isEmpty ? 'Unknown author' : authors,
      coverUrl: cover is int && cover > 0
          ? 'https://covers.openlibrary.org/b/id/$cover-L.jpg'
          : '',
      genres: _genres(_strings(doc['subject'])),
      totalPages: pages != null && pages > 0 ? pages : null,
      publisher: _strings(edition['publisher']).firstOrNull,
      publishedDate:
          _strings(edition['publish_date']).firstOrNull ??
          doc['first_publish_year']?.toString(),
      language: _strings(edition['language']).firstOrNull,
      isbn10: isbns.where((isbn) => isbn.length == 10).firstOrNull,
      isbn13: isbns.where((isbn) => isbn.length == 13).firstOrNull,
      infoLink: 'https://$_host/works/$id',
    );
  }

  static List<String> _strings(Object? value) =>
      value is List ? value.whereType<String>().toList() : const [];

  /// Readers tag books freely on Open Library ("foster homes", "Open Library
  /// Staff Picks"), so only subjects that are plainly a genre are kept.
  static List<String> _genres(List<String> subjects) {
    final found = <String>{};
    for (final subject in subjects) {
      final genre = _genreFor[subject.toLowerCase().trim()];
      if (genre != null) found.add(genre);
    }
    return found.take(3).toList();
  }

  static const _genreFor = {
    'fiction': 'Fiction',
    'nonfiction': 'Non-fiction',
    'non-fiction': 'Non-fiction',
    'biography': 'Biography',
    'biography & autobiography': 'Biography',
    'business': 'Business',
    'fantasy': 'Fantasy',
    'fantasy fiction': 'Fantasy',
    'history': 'History',
    'mystery': 'Mystery',
    'mystery fiction': 'Mystery',
    'detective and mystery stories': 'Mystery',
    'philosophy': 'Philosophy',
    'poetry': 'Poetry',
    'psychology': 'Psychology',
    'romance': 'Romance',
    'romance fiction': 'Romance',
    'science': 'Science',
    'science fiction': 'Science fiction',
    'self-help': 'Self-help',
    'thriller': 'Thriller',
    'thrillers': 'Thriller',
  };
}
