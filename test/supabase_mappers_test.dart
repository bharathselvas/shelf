import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/mock/mock_book_repository.dart';
import 'package:shelf/data/mock/mock_catalogue.dart';
import 'package:shelf/data/supabase/mappers/book_mapper.dart';
import 'package:shelf/data/supabase/mappers/profile_mapper.dart';
import 'package:shelf/data/supabase/mappers/shelf_book_mapper.dart';
import 'package:shelf/data/supabase/supabase_repository_error.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';

/// Row fixtures shaped exactly like PostgREST JSON: strings for text,
/// numbers for integers, `List<Object?>` for `text[]`, and an embedded
/// `books` object inside a `user_books` row.
Map<String, dynamic> bookRow({
  String id = 'book-001',
  String title = 'Interior Architecture',
  String author = 'Francis D.K. Ching',
  String coverUrl = 'https://example.test/cover.jpg',
  Object? synopsis = 'A visual study of interior space.',
  Object? genres = const ['Fantasy', 'Adventure'],
  Object? pageCount = 480,
}) {
  return {
    'id': id,
    'title': title,
    'author': author,
    'cover_url': coverUrl,
    'synopsis': synopsis,
    'genres': genres,
    'page_count': pageCount,
  };
}

Map<String, dynamic> userBookRow({
  Object? status = 'WANT_TO_READ',
  Object? currentPage = 0,
  String bookId = 'book-001',
  Map<String, dynamic>? book,
}) {
  return {
    'status': status,
    'current_page': currentPage,
    'book_id': bookId,
    'books': book ?? bookRow(id: bookId),
  };
}

void main() {
  group('BookMapper', () {
    test('maps every books column onto the domain fields', () {
      final book = BookMapper.fromRow(bookRow());

      expect(book.id, 'book-001');
      expect(book.title, 'Interior Architecture');
      expect(book.author, 'Francis D.K. Ching');
      expect(book.coverUrl, 'https://example.test/cover.jpg');
      expect(book.synopsis, 'A visual study of interior space.');
      expect(book.genres, ['Fantasy', 'Adventure']);
      expect(book.totalPages, 480);
    });

    test('keeps the text primary key as a string, not a UUID', () {
      final book = BookMapper.fromRow(bookRow(id: 'book-042'));
      expect(book.id, 'book-042');
      expect(book.id, isA<String>());
    });

    test('passes a NULL synopsis through as null, not empty string', () {
      final book = BookMapper.fromRow(bookRow(synopsis: null));
      expect(book.synopsis, isNull);
    });

    test('treats an empty genres array as no genres', () {
      final book = BookMapper.fromRow(bookRow(genres: <Object?>[]));
      expect(book.genres, isEmpty);
    });

    test('rejects a missing NOT NULL column instead of inventing a value', () {
      final row = bookRow()..remove('title');

      expect(
        () => BookMapper.fromRow(row),
        throwsA(
          isA<SupabaseRepositoryException>().having(
            (e) => e.kind,
            'kind',
            SupabaseFailureKind.unexpected,
          ),
        ),
      );
    });

    test('rejects a wrongly typed page_count', () {
      expect(
        () => BookMapper.fromRow(bookRow(pageCount: 'many')),
        throwsA(isA<SupabaseRepositoryException>()),
      );
    });

    test('exposes page_count as the progress denominator for user_books', () {
      expect(BookMapper.pageCountOf(bookRow(pageCount: 356)), 356);
    });

    test('accepts a JSON number for page_count', () {
      final book = BookMapper.fromRow(bookRow(pageCount: 356));
      expect(book.totalPages, 356);
    });
  });

  group('BookMapper.matchesQuery mirrors the catalogue search contract', () {
    // The Dart predicate that filters database candidates must agree with the
    // existing in-memory implementation, otherwise Supabase search would drift
    // from the behaviour the UI was built against.
    test('agrees with MockBookRepository on every catalogue book', () async {
      final mock = MockBookRepository();
      final books = MockCatalogue.catalogue();

      const queries = [
        '',
        'a',
        'interior',
        'INTERIOR',
        'ching',
        'fantasy',
        'FANTASY',
        'Non-fiction',
        'technology',
        'zzz-no-match',
        '  spaced  ',
        'science',
        'fic',
      ];

      for (final query in queries) {
        final fromMock = await mock.searchBooks(query);
        final q = query.trim().toLowerCase();

        final fromPredicate = q.isEmpty
            ? books
            : books
                  .where((b) => BookMapper.matchesQuery(b, q))
                  .toList();

        expect(
          fromPredicate.map((b) => b.id).toList(),
          fromMock.map((b) => b.id).toList(),
          reason: 'search parity broke for query "$query"',
        );
      }
    });
  });

  group('ShelfBookMapper', () {
    test('maps user_books plus its embedded book onto a ShelfBook', () {
      final entry = ShelfBookMapper.fromRow(userBookRow());

      expect(entry.id, 'book-001');
      expect(entry.title, 'Interior Architecture');
      expect(entry.status, ReadingStatus.wantToRead);
      expect(entry.currentPage, 0);
      expect(entry.totalPages, 480);
    });

    test('maps each reading_status label to its domain value', () {
      expect(
        ShelfBookMapper.fromRow(userBookRow(status: 'WANT_TO_READ')).status,
        ReadingStatus.wantToRead,
      );
      expect(
        ShelfBookMapper.fromRow(userBookRow(status: 'READING')).status,
        ReadingStatus.reading,
      );
      expect(
        ShelfBookMapper.fromRow(userBookRow(status: 'FINISHED')).status,
        ReadingStatus.finished,
      );
    });

    test('writes each domain status back to its database label', () {
      expect(
        ShelfBookMapper.statusToDatabase(ReadingStatus.wantToRead),
        'WANT_TO_READ',
      );
      expect(ShelfBookMapper.statusToDatabase(ReadingStatus.reading), 'READING');
      expect(
        ShelfBookMapper.statusToDatabase(ReadingStatus.finished),
        'FINISHED',
      );
    });

    test('status labels round-trip in both directions', () {
      for (final status in ReadingStatus.values) {
        expect(
          ShelfBookMapper.statusFromDatabase(
            ShelfBookMapper.statusToDatabase(status),
          ),
          status,
        );
      }
    });

    test('refuses an unknown status instead of defaulting it', () {
      expect(
        () => ShelfBookMapper.fromRow(userBookRow(status: 'ABANDONED')),
        throwsA(
          isA<SupabaseRepositoryException>().having(
            (e) => e.kind,
            'kind',
            SupabaseFailureKind.unexpected,
          ),
        ),
      );
    });

    test('stores only current_page, never a computed percentage', () {
      final row = userBookRow(status: 'READING', currentPage: 120);

      expect(row.containsKey('progress_percent'), isFalse);
      final entry = ShelfBookMapper.fromRow(row);
      expect(entry.currentPage, 120);
      // The percentage stays a derived domain value, never a stored column.
      expect(entry.progressPercent, closeTo(0.25, 1e-9));
    });

    test('leaves clamping to the domain rather than clamping itself', () {
      final entry = ShelfBookMapper.fromRow(
        userBookRow(status: 'READING', currentPage: 9999),
      );
      expect(entry.currentPage, 480);
    });

    test('reports a missing embedded book instead of dropping the entry', () {
      final row = userBookRow()..remove('books');

      expect(
        () => ShelfBookMapper.fromRow(row),
        throwsA(isA<SupabaseRepositoryException>()),
      );
    });

    test('reads totalPages from the book, not the user_books snapshot', () {
      final row = userBookRow(currentPage: 100);
      // A stale snapshot in the row must not change the book's page count.
      row['page_count'] = 12;

      expect(ShelfBookMapper.fromRow(row).totalPages, 480);
    });
  });

  group('ProfileMapper', () {
    test('maps every profiles column onto the domain fields', () {
      final profile = ProfileMapper.fromRow({
        'id': '3f2b1c4d-0000-4000-8000-000000000001',
        'display_name': 'Alex Chen',
        'avatar_url': 'https://example.test/a.png',
        'member_since': '2019',
      });

      expect(profile.id, '3f2b1c4d-0000-4000-8000-000000000001');
      expect(profile.name, 'Alex Chen');
      expect(profile.avatarUrl, 'https://example.test/a.png');
      expect(profile.memberSince, '2019');
    });

    test('maps NULL optional columns to empty strings, not invented data', () {
      final profile = ProfileMapper.fromRow({
        'id': '3f2b1c4d-0000-4000-8000-000000000001',
        'display_name': 'Reader',
        'avatar_url': null,
        'member_since': null,
      });

      expect(profile.avatarUrl, isEmpty);
      expect(profile.memberSince, isEmpty);
    });

    test('rejects a NULL display_name, which the schema forbids', () {
      expect(
        () => ProfileMapper.fromRow({
          'id': 'x',
          'display_name': null,
          'avatar_url': null,
          'member_since': null,
        }),
        throwsA(isA<SupabaseRepositoryException>()),
      );
    });
  });

  group('domain invariants still own progress', () {
    test('finishing a shelved book snaps to the full page count', () {
      final entry = ShelfBookMapper.fromRow(
        userBookRow(status: 'READING', currentPage: 100),
      ).withStatus(ReadingStatus.finished);

      expect(entry.currentPage, 480);
    });

    test('moving back to want-to-read resets progress to zero', () {
      final entry = ShelfBookMapper.fromRow(
        userBookRow(status: 'READING', currentPage: 100),
      ).withStatus(ReadingStatus.wantToRead);

      expect(entry.currentPage, 0);
    });

    test('a zero-page book never yields NaN progress', () {
      final entry = ShelfBookMapper.fromRow(
        userBookRow(status: 'READING', currentPage: 5, book: bookRow(pageCount: 0)),
      );

      expect(entry.progressPercent, 0);
      expect(entry.currentPage, 0);
    });
  });

  group('BookMapper contract', () {
    test('produces an independent Book, so callers cannot mutate the row', () {
      final first = BookMapper.fromRow(bookRow());
      final second = BookMapper.fromRow(bookRow());

      expect(identical(first, second), isFalse);
      expect(first, isNot(same(second)));
    });

    test('the mapped Book satisfies the domain type', () {
      final Book book = BookMapper.fromRow(bookRow());
      expect(book.copy().id, book.id);
    });
  });
}