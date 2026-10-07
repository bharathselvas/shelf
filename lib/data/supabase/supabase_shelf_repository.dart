import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/book.dart';
import '../../domain/models/reading_status.dart';
import '../../domain/models/shelf_book.dart';
import '../../domain/repositories/shelf_repository.dart';
import 'mappers/shelf_book_mapper.dart';
import 'supabase_auth_context.dart';
import 'supabase_error_translator.dart';
import 'supabase_repository_error.dart';

/// Supabase-backed [ShelfRepository] over `user_books` joined to `books`.
///
/// Ownership: every statement is scoped by the session's user id, obtained
/// from the Supabase client and never from the UI or from application state.
/// That id narrows the query; it does not grant access — Phase 3.2 RLS
/// independently enforces `auth.uid() = user_id`, so this class cannot reach
/// another reader's rows even if the id were wrong. No write policy is
/// relaxed, no service-role key is used, and the client runs under whatever
/// session (or lack of one) the user has.
///
/// Invariants: this class does not decide what a legal shelf entry is. It
/// re-reads the current entry, hands it to [ShelfBook] (`withStatus`,
/// `withProgress`) to obtain the new value, and persists that. So clamping,
/// finish-snapping and reset-to-zero stay in the domain where they are
/// defined, and the repository only writes what it was given.
///
/// The database remains authoritative for integrity: the `(user_id, book_id)`
/// primary key rejects duplicate adds, the foreign key rejects unknown books
/// and `CHECK (current_page <= page_count)` rejects impossible progress. The
/// pre-checks below exist to honour the `bool` contract, not to replace those
/// constraints.
class SupabaseShelfRepository implements ShelfRepository {
  SupabaseShelfRepository(this._client);

  final SupabaseClient _client;

  /// The reader's whole library, oldest entry first (matching the insertion
  /// order the in-memory repository returns).
  ///
  /// Throws [SupabaseRepositoryException] with
  /// [SupabaseFailureKind.unauthenticated] when signed out.
  @override
  Future<List<ShelfBook>> getShelf() async {
    final userId = await requireAuthenticatedUserId(_client);
    try {
      final response = await _client
          .from('user_books')
          .select(ShelfBookMapper.selectColumns)
          .eq('user_id', userId)
          .order('created_at', ascending: true);
      return response.map(ShelfBookMapper.fromRow).toList();
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }

  @override
  Future<ShelfBook?> getEntry(String bookId) async {
    final userId = await requireAuthenticatedUserId(_client);
    try {
      final response = await _client
          .from('user_books')
          .select(ShelfBookMapper.selectColumns)
          .eq('user_id', userId)
          .eq('book_id', bookId)
          .limit(1);
      if (response.isEmpty) return null;
      return ShelfBookMapper.fromRow(response.first);
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }

  /// Shelves [book] as WANT_TO_READ.
  ///
  /// Returns `false`, changing nothing, when the book is already shelved —
  /// the composite primary key is the real guarantee; the check below only
  /// spares the reader a database error.
  @override
  Future<bool> addBook(Book book) async {
    final userId = await requireAuthenticatedUserId(_client);

    // The catalogue row supplies the progress denominator, so the snapshot in
    // `user_books.page_count` starts equal to `books.page_count` and the CHECK
    // constraint validates against the book's real length.
    final int pageCount;
    try {
      final catalogue = await _client
          .from('books')
          .select('page_count')
          .eq('id', book.id)
          .limit(1);
      if (catalogue.isEmpty) return false;
      pageCount = _pageCountOf(catalogue.first);
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }

    try {
      final response = await _client
          .from('user_books')
          .insert({
            'user_id': userId,
            'book_id': book.id,
            'status': ShelfBookMapper.statusToDatabase(
              ReadingStatus.wantToRead,
            ),
            'current_page': 0,
            'page_count': pageCount,
          })
          .select('book_id');

      // An empty result means RLS matched no row for the insert, i.e. the
      // write was refused. Report it as "nothing changed", never as success.
      return response.isNotEmpty;
    } catch (e) {
      final translated = SupabaseErrorTranslator.translate(e);
      if (translated.kind == SupabaseFailureKind.conflict) return false;
      throw translated;
    }
  }

  @override
  Future<bool> updateStatus(String bookId, ReadingStatus status) async {
    final userId = await requireAuthenticatedUserId(_client);
    final current = await getEntry(bookId);
    if (current == null) return false;
    if (current.status == status) return false;

    // The domain decides the resulting page: finishing snaps to the full page
    // count, returning to want-to-read resets to zero, reading keeps it.
    return _persist(userId, current.withStatus(status));
  }

  @override
  Future<bool> updateProgress(String bookId, int page) async {
    final userId = await requireAuthenticatedUserId(_client);
    final current = await getEntry(bookId);
    if (current == null) return false;

    // The domain clamps to `0..totalPages`, which is also what makes the
    // `current_page <= page_count` check satisfiable.
    final next = current.withProgress(page);
    if (next.currentPage == current.currentPage) return false;

    return _persist(userId, next);
  }

  @override
  Future<bool> removeBook(String bookId) async {
    final userId = await requireAuthenticatedUserId(_client);
    try {
      final response = await _client
          .from('user_books')
          .delete()
          .eq('user_id', userId)
          .eq('book_id', bookId)
          .select('book_id');
      return response.isNotEmpty;
    } catch (e) {
      throw SupabaseErrorTranslator.translate(e);
    }
  }

  /// Writes the status and progress of one shelf entry.
  ///
  /// [next] is the domain's own answer, so the values persisted here are the
  /// values the [ShelfBook] invariants produced — including
  /// `page_count = next.totalPages`, which keeps the per-row snapshot equal to
  /// the book's real length and makes
  /// `CHECK (current_page <= page_count)` hold by construction.
  ///
  /// An empty result means no row matched — absent, or invisible to this
  /// session — which the contract reports as `false`.
  Future<bool> _persist(String userId, ShelfBook next) async {
    try {
      final response = await _client
          .from('user_books')
          .update({
            'status': ShelfBookMapper.statusToDatabase(next.status),
            'current_page': next.currentPage,
            'page_count': next.totalPages ?? 0, // Supabase schema predates nullable counts
          })
          .eq('user_id', userId)
          .eq('book_id', next.id)
          .select('book_id');
      return response.isNotEmpty;
    } catch (e) {
      final translated = SupabaseErrorTranslator.translate(e);
      // The database refused the row (CHECK / PK). Nothing was written.
      if (translated.kind == SupabaseFailureKind.conflict) return false;
      throw translated;
    }
  }

  int _pageCountOf(Map<String, dynamic> row) {
    final value = row['page_count'];
    if (value is num) return value.toInt();
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'books.page_count was expected to be an integer but was '
      '${value.runtimeType}.',
    );
  }
}