/// Failure taxonomy for the Supabase repository implementations.
///
/// The application layer already has a working error strategy and Phase 3.3
/// does not change it: [ShelfState] catches anything a repository throws and
/// exposes it via `initError` (startup) or `lastError` (mutation), while
/// expected rejections return `false` without touching either. So this is a
/// single exception type carrying a [kind] — deliberately not a Result
/// framework, which the current application cannot consume.
///
/// Expected rejections stay off this type: `ShelfRepository` already spells
/// "not on the shelf" as `false`, and `addBook` already spells "already
/// shelved" as `false`. [kind] therefore only describes failures the
/// application could not have expressed as `false`.
enum SupabaseFailureKind {
  /// No authenticated session, so user-owned rows are unreachable.
  ///
  /// This is the expected state until Phase 3.4 adds authentication. It is a
  /// hard stop for `user_books` / `profiles` access, never a reason to
  /// substitute an identity.
  unauthenticated,

  /// A row the contract requires does not exist (e.g. a signed-in user with
  /// no `profiles` row, which the Phase 3.2 trigger should have created).
  notFound,

  /// The database rejected the write on integrity grounds — most often the
  /// `user_books` primary key rejecting a duplicate shelf entry.
  conflict,

  /// Transport or database availability failure (DNS, TLS, timeout, a
  /// dropped connection). Retrying later may succeed.
  network,

  /// Anything else: a constraint violation, a malformed row, or a bug.
  unexpected,
}

/// Thrown by the Supabase repositories. Implements [Exception] so the existing
/// `ShelfState` catch-all reports it without any new plumbing.
///
/// Never carries credentials, tokens or row values: `details` and `hint` from
/// PostgREST are dropped deliberately because a check-violation detail embeds
/// the offending row. The Postgres [code] and `message` are kept, since
/// neither contains values — constraint names are the useful part.
class SupabaseRepositoryException implements Exception {
  const SupabaseRepositoryException(this.kind, this.message, {this.code});

  const SupabaseRepositoryException.unauthenticated([
    this.message =
        'Not signed in: this operation reads or writes your own rows, which '
        'row-level security only allows for an authenticated session. '
        'Authentication arrives in Phase 3.4.',
  ]) : kind = SupabaseFailureKind.unauthenticated,
       code = null;

  final SupabaseFailureKind kind;

  /// Human-readable cause. Names tables, columns and constraints only.
  final String message;

  /// Postgres error code when the failure came from the database.
  final String? code;

  @override
  String toString() {
    final suffix = code == null ? '' : ' (pgcode $code)';
    return 'SupabaseRepositoryException.${kind.name}: $message$suffix';
  }
}