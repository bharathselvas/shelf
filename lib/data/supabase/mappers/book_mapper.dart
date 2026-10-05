import '../../../domain/models/book.dart';
import '../supabase_repository_error.dart';

/// Translates `books` rows into [Book] values.
///
/// This is the only place that knows the column names of the `books` table, so
/// `Map<String, dynamic>` and PostgREST shapes stop here and never reach the
/// domain or application layers.
///
/// Column mapping (Phase 3.2 `books`):
///
/// ```text
/// id         -> Book.id          (text PK; the domain's own id, not a UUID)
/// title      -> Book.title
/// author     -> Book.author
/// cover_url  -> Book.coverUrl
/// synopsis   -> Book.synopsis    (nullable column -> nullable field)
/// genres     -> Book.genres      (text[] -> List<String>)
/// page_count -> Book.totalPages
/// ```
abstract final class BookMapper {
  /// Columns read by the book repository, in a stable order.
  static const String selectColumns = 'id, title, author, cover_url, '
      'synopsis, genres, page_count';

  /// Builds a [Book] from a `books` row.
  ///
  /// Throws [SupabaseRepositoryException] when a column is missing or has the
  /// wrong type: every column mapped here is `NOT NULL` in the schema, so a
  /// malformed row is a real defect and must not become a half-empty [Book].
  static Book fromRow(Map<String, dynamic> row) {
    return Book(
      id: _requiredString(row, 'id'),
      title: _requiredString(row, 'title'),
      author: _requiredString(row, 'author'),
      coverUrl: _requiredString(row, 'cover_url'),
      synopsis: _nullableString(row, 'synopsis'),
      genres: _stringList(row, 'genres'),
      totalPages: _requiredInt(row, 'page_count'),
    );
  }

  /// The progress denominator for a catalogue row, as stored in
  /// `user_books.page_count`.
  ///
  /// `books.page_count` is the single source of truth for how long a book is;
  /// `user_books.page_count` is a per-row snapshot of it, which is what the
  /// `CHECK (current_page <= page_count)` constraint validates progress
  /// against. Both are written from this one value so the snapshot cannot
  /// drift from the book it describes.
  static int pageCountOf(Map<String, dynamic> row) =>
      _requiredInt(row, 'page_count');

  /// Matches the `BookRepository.searchBooks` contract: case-insensitive
  /// substring over title, author and any genre.
  ///
  /// Kept here so the Dart-side filter applied to database candidates is
  /// provably the same predicate the in-memory catalogue uses.
  static bool matchesQuery(Book book, String lowerCasedQuery) {
    return book.title.toLowerCase().contains(lowerCasedQuery) ||
        book.author.toLowerCase().contains(lowerCasedQuery) ||
        book.genres.any((g) => g.toLowerCase().contains(lowerCasedQuery));
  }

  static String _requiredString(Map<String, dynamic> row, String column) {
    final value = row[column];
    if (value is String) return value;
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'books.$column was expected to be text but was '
      '${value.runtimeType}.',
    );
  }

  static String? _nullableString(Map<String, dynamic> row, String column) {
    final value = row[column];
    if (value == null) return null;
    if (value is String) return value;
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'books.$column was expected to be text or null but was '
      '${value.runtimeType}.',
    );
  }

  static int _requiredInt(Map<String, dynamic> row, String column) {
    final value = row[column];
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw SupabaseRepositoryException(
      SupabaseFailureKind.unexpected,
      'books.$column was expected to be an integer but was '
      '${value.runtimeType}.',
    );
  }

  /// `text[]` arrives as `List<Object?>` over JSON. Entries are coerced to
  /// text and a non-list column is a defect rather than an empty genre list,
  /// so a mapping bug cannot masquerade as "this book has no genres".
  static List<String> _stringList(Map<String, dynamic> row, String column) {
    final value = row[column];
    if (value == null) return const [];
    if (value is! List) {
      throw SupabaseRepositoryException(
        SupabaseFailureKind.unexpected,
        'books.$column was expected to be an array but was '
        '${value.runtimeType}.',
      );
    }
    return List<String>.unmodifiable(value.map((e) => e?.toString() ?? ''));
  }
}