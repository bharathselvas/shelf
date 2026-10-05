import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/book.dart';
import '../../domain/repositories/book_repository.dart';
import 'mappers/book_mapper.dart';
import 'supabase_error_translator.dart';

/// Supabase-backed [BookRepository] over the global `books` catalogue.
///
/// The Phase 3.2 policy grants `SELECT` to both `anon` and `authenticated`, so
/// catalogue browsing works with no session at all — which matches the V1 flow
/// of searching before signing in. This repository therefore never checks for
/// a user: it only ever reads, and it has no write path.
///
/// No `Map<String, dynamic>` or PostgREST type escapes this class; rows are
/// mapped to [Book] by [BookMapper] before anything else sees them.
class SupabaseBookRepository implements BookRepository {
  SupabaseBookRepository(this._client);

  final SupabaseClient _client;

  /// Case-insensitive substring search over title, author and genres.
  ///
  /// Postgres cannot apply `ILIKE` to a `text[]`, so genre matching is
  /// expressed as array *containment* (`cs`) — whole-element, not substring.
  /// That is a deliberate, reported limitation rather than a silent one; see
  /// the phase report. Everything else keeps full contract parity:
  ///
  /// * `title` / `author` use `ILIKE` with the Phase 3.2 trigram index able to
  ///   serve `title`.
  /// * The Dart-side [BookMapper.matchesQuery] pass is authoritative, so the
  ///   database only ever *narrows* candidates — a row that reaches the filter
  ///   is still judged by the exact contract predicate.
  ///
  /// An empty query returns the whole catalogue, matching the mock.
  @override
  Future<List<Book>> searchBooks(String query) async {
    final trimmed = query.trim();
    final q = trimmed.toLowerCase();
    if (q.isEmpty) return getCatalogue();

    final rows = await _candidates(trimmed, q);
    return rows
        .map(BookMapper.fromRow)
        .where((book) => BookMapper.matchesQuery(book, q))
        .toList();
  }

  @override
  Future<List<Book>> getCatalogue() async {
    try {
      final response = await _client
          .from('books')
          .select(BookMapper.selectColumns)
          .order('title', ascending: true);
      return _mapRows(response);
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }

  @override
  Future<Book?> getBook(String id) async {
    try {
      final response = await _client
          .from('books')
          .select(BookMapper.selectColumns)
          .eq('id', id)
          .limit(1);
      if (response.isEmpty) return null;
      return BookMapper.fromRow(response.first);
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }

  /// The rows worth filtering in Dart for [rawQuery] / [lowerCasedQuery].
  ///
  /// Uses the indexed `title` search plus author and genre alternatives in one
  /// round trip. A query containing characters that are structural to the
  /// PostgREST filter grammar (`,` `(` `)` `*` `"` `\` `:`) cannot be
  /// expressed as a filter safely, so it falls back to the full catalogue and
  /// lets the Dart predicate decide — slower, but exactly correct, and never
  /// a filter-parsing error.
  Future<List<Map<String, dynamic>>> _candidates(
    String rawQuery,
    String lowerCasedQuery,
  ) async {
    try {
      final base = _client.from('books').select(BookMapper.selectColumns);

      // `.or()` lives on the filter builder, so it must be applied before
      // `.order()` narrows the type back to the transform builder.
      final narrowed = _isFilterSafe(rawQuery)
          ? base.or(_filterTerms(rawQuery, lowerCasedQuery))
          : base;

      final response = await narrowed.order('title', ascending: true);
      return response;
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }

  /// The PostgREST `or` expression for [rawQuery] / [lowerCasedQuery].
  static String _filterTerms(String rawQuery, String lowerCasedQuery) {
    // PostgREST wildcards: `*` stands in for `%` inside like/ilike values.
    final pattern = '*$lowerCasedQuery*';

    // Array containment (`cs`) is case-sensitive and whole-element, so offer
    // the query in both the reader's casing and lower case. Extra candidates
    // are harmless: the Dart filter is authoritative.
    final genreTerms = <String>{
      'genres.cs.{$rawQuery}',
      if (rawQuery != lowerCasedQuery) 'genres.cs.{$lowerCasedQuery}',
    };

    return [
      'title.ilike.$pattern',
      'author.ilike.$pattern',
      ...genreTerms,
    ].join(',');
  }

  /// Whether [query] can be embedded in a PostgREST filter value without
  /// changing the filter's structure.
  static bool _isFilterSafe(String query) {
    const structural = r'[*,()"\:`]';
    return !RegExp(structural).hasMatch(query);
  }

  List<Book> _mapRows(List<Map<String, dynamic>> rows) =>
      rows.map(BookMapper.fromRow).toList();
}