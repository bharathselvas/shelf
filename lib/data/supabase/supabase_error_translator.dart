import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_repository_error.dart';

/// Translates Supabase/PostgREST failures into
/// [SupabaseRepositoryException] so nothing above the repository boundary has
/// to know these types exist.
///
/// Classification is driven by the Postgres `code`, never by message text, so
/// it cannot be thrown off by a translated or reworded server message.
///
/// Note on row-level security: PostgREST does not report a policy rejection as
/// an error. `SELECT` returns fewer rows and `INSERT`/`UPDATE`/`DELETE` match
/// nothing, which is why the repositories also filter by the session's user id
/// — RLS is the guarantee, the filter is the efficiency.
abstract final class SupabaseErrorTranslator {
  /// Postgres unique violation.
  static const String _uniqueViolation = '23505';

  /// Postgres foreign key violation.
  static const String _foreignKeyViolation = '23503';

  /// Postgres check violation — e.g. `current_page <= page_count`.
  static const String _checkViolation = '23514';

  /// PostgREST's code for "`.single()` matched no row".
  static const String _noRowsReturned = 'PGRST116';

  /// Class 08 (connection), 53 (insufficient resources), 57P0x (operator
  /// intervention) and 40P01 (deadlock) all mean "try again", not "your data is
  /// wrong".
  static const List<String> _retryablePrefixes = ['08', '53', '57P0', '40P'];

  /// Maps any error thrown by the client into a repository exception.
  static SupabaseRepositoryException translate(Object error) {
    if (error is SupabaseRepositoryException) return error;

    if (error is PostgrestException) {
      return SupabaseRepositoryException(
        _kindOf(error.code),
        error.message,
        code: error.code,
      );
    }

    if (error is AuthException) {
      return SupabaseRepositoryException(
        SupabaseFailureKind.unauthenticated,
        'Supabase rejected the request as unauthenticated: ${error.message}',
      );
    }

    return SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'Unexpected Supabase failure (${error.runtimeType}).',
    );
  }

  static SupabaseFailureKind _kindOf(String? code) {
    if (code == null) return SupabaseFailureKind.unexpected;
    if (code == _uniqueViolation || code == _checkViolation) {
      return SupabaseFailureKind.conflict;
    }
    if (code == _foreignKeyViolation || code == _noRowsReturned) {
      return SupabaseFailureKind.notFound;
    }
    for (final prefix in _retryablePrefixes) {
      if (code.startsWith(prefix)) return SupabaseFailureKind.network;
    }
    return SupabaseFailureKind.unexpected;
  }
}
