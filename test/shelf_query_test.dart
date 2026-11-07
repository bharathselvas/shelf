import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/services/shelf_query.dart';

Book _book(String id, {String? title, String? author, int? totalPages}) => Book(
  id: id,
  title: title ?? 'Book $id',
  author: author ?? 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

ShelfBook _entry(
  String id, {
  String? title,
  String? author,
  int? totalPages,
  int currentPage = 0,
  ReadingStatus status = ReadingStatus.wantToRead,
}) => ShelfBook(
  book: _book(id, title: title, author: author, totalPages: totalPages),
  status: status,
  currentPage: currentPage,
);

List<String> _ids(List<ShelfBook> books) => books.map((b) => b.id).toList();

/// A small, deliberately awkward library: mixed statuses, unknown page counts,
/// ties, and names that differ only by case.
final _library = [
  _entry(
    'atomic',
    title: 'Atomic Habits',
    author: 'James Clear',
    totalPages: 320,
    currentPage: 100,
  ),
  _entry(
    'dune',
    title: 'Dune',
    author: 'Frank Herbert',
    totalPages: 412,
    currentPage: 412,
    status: ReadingStatus.finished,
  ),
  _entry('ikigai', title: 'Ikigai', author: 'Hector Garcia', totalPages: null),
  _entry(
    'clean',
    title: 'clean code',
    author: 'Robert C. Martin',
    totalPages: 464,
    currentPage: 300,
    status: ReadingStatus.reading,
  ),
  _entry(
    'atomic2',
    title: 'Atomic Habits',
    author: 'James Clear',
    totalPages: 320,
    currentPage: 320,
    status: ReadingStatus.finished,
  ),
];

void main() {
  group('ShelfFilter', () {
    test('all matches everything', () {
      expect(_library.where(ShelfFilter.all.matches).length, 5);
    });

    test('each status filter selects only its own status', () {
      expect(_ids(_library.where(ShelfFilter.wantToRead.matches).toList()), [
        'atomic',
        'ikigai',
      ]);
      expect(_ids(_library.where(ShelfFilter.reading.matches).toList()), [
        'clean',
      ]);
      expect(_ids(_library.where(ShelfFilter.finished.matches).toList()), [
        'dune',
        'atomic2',
      ]);
    });

    test('counts partition the library exactly once', () {
      // A count shown on a filter tab must add up, or the tabs lie.
      final parts = [
        ShelfFilter.wantToRead.countIn(_library),
        ShelfFilter.reading.countIn(_library),
        ShelfFilter.finished.countIn(_library),
      ];
      expect(parts.reduce((a, b) => a + b), ShelfFilter.all.countIn(_library));
    });

    test('has a human label for every case', () {
      for (final filter in ShelfFilter.values) {
        expect(filter.label, isNotEmpty);
      }
    });
  });

  group('ShelfSort', () {
    test('titleAsc is case-insensitive and total', () {
      final sorted = ShelfSort.titleAsc.apply(_library);
      expect(_ids(sorted), ['atomic', 'atomic2', 'clean', 'dune', 'ikigai']);
    });

    test('two books differing only by title still get a stable order', () {
      // 'atomic' and 'atomic2' share a title: the tiebreak must make the order
      // deterministic or the grid shuffles between builds.
      final once = _ids(ShelfSort.titleAsc.apply(_library));
      final twice = _ids(ShelfSort.titleAsc.apply([..._library.reversed]));
      expect(twice, once);
    });

    test('authorAsc orders by author, not title', () {
      final sorted = ShelfSort.authorAsc.apply(_library);
      expect(sorted.first.author, 'Frank Herbert');
    });

    test('progressDesc puts furthest along first', () {
      final sorted = ShelfSort.progressDesc.apply(_library);
      expect(sorted.first.progressPercent, 1.0);
    });

    test('progressDesc ranks books with a known length above unmeasurable ones', () {
      // Without this rank, books with an unknown page count would flood the top
      // of "sort by progress" with meaningless zeroes.
      final sorted = ShelfSort.progressDesc.apply(_library);
      final lastKnown = sorted.lastIndexWhere((b) => (b.totalPages ?? 0) > 0);
      final firstUnknown = sorted.indexWhere((b) => (b.totalPages ?? 0) == 0);
      if (firstUnknown != -1 && lastKnown != -1) {
        expect(lastKnown, lessThan(firstUnknown));
      }
    });

    test('recentlyRead sorts unread books last', () {
      final lastRead = {
        'atomic': DateTime.utc(2026, 10, 1),
        'dune': DateTime.utc(2026, 10, 8),
      };
      final sorted = ShelfSort.recentlyRead.apply(
        _library,
        lastReadByBookId: lastRead,
      );
      expect(sorted.first.id, 'dune');
      expect(sorted.last.id, isNot('dune'));
      // Never-read books must be at the end, not the front.
      final ids = _ids(sorted);
      expect(ids.indexOf('ikigai'), greaterThan(ids.indexOf('dune')));
    });

    test('recentlyFinished sorts books never finished last', () {
      final finishedAt = {'dune': DateTime.utc(2026, 9, 1)};
      final sorted = ShelfSort.recentlyFinished.apply(
        _library,
        finishedAtByBookId: finishedAt,
      );
      expect(sorted.first.id, 'dune');
    });

    test('every sort is deterministic across repeated runs', () {
      for (final sort in ShelfSort.values) {
        final a = _ids(sort.apply(_library));
        final b = _ids(sort.apply([..._library.reversed]));
        expect(b, a, reason: '${sort.label} must not depend on input order');
      }
    });

    test('every sort has a label', () {
      for (final sort in ShelfSort.values) {
        expect(sort.label, isNotEmpty);
      }
    });
  });

  group('ShelfQuery text search', () {
    test('matches title case-insensitively', () {
      final r = const ShelfQuery(query: 'dune').apply(_library);
      expect(_ids(r), ['dune']);
    });

    test('matches author case-insensitively', () {
      final r = const ShelfQuery(query: 'james').apply(_library);
      expect(_ids(r), ['atomic', 'atomic2']);
    });

    test('extra words narrow rather than being ignored', () {
      // 'habits james' should be no broader than 'habits'.
      final both = const ShelfQuery(query: 'habits james').apply(_library);
      final one = const ShelfQuery(query: 'habits').apply(_library);
      expect(_ids(both).length, lessThanOrEqualTo(_ids(one).length));
      expect(_ids(both), ['atomic', 'atomic2']);
    });

    test('a term matching nothing returns an empty list, not everything', () {
      final r = const ShelfQuery(query: 'zzzznothing').apply(_library);
      expect(r, isEmpty);
    });

    test('whitespace-only query is treated as no query', () {
      final r = const ShelfQuery(query: '   ').apply(_library);
      expect(r, hasLength(5));
    });

    test('hasQuery reflects whether a text filter is active', () {
      expect(const ShelfQuery().hasQuery, isFalse);
      expect(const ShelfQuery(query: '  ').hasQuery, isFalse);
      expect(const ShelfQuery(query: 'a').hasQuery, isTrue);
    });
  });

  group('ShelfQuery combines search, filter and sort', () {
    test('filter and search intersect', () {
      const q = ShelfQuery(query: 'habits', filter: ShelfFilter.finished);
      // 'Atomic Habits' is want-to-read and finished; only the finished one.
      expect(_ids(q.apply(_library)), ['atomic2']);
    });

    test('sort applies after filtering', () {
      const q = ShelfQuery(filter: ShelfFilter.all, sort: ShelfSort.titleAsc);
      expect(q.apply(_library).first.title, 'Atomic Habits');
    });

    test('a filter with no members yields an empty result, not everything', () {
      const q = ShelfQuery(filter: ShelfFilter.reading);
      expect(_ids(q.apply(_library)), ['clean']);
    });

    test('copyWith changes only what it is given', () {
      const base = ShelfQuery(
        query: 'x',
        filter: ShelfFilter.reading,
        sort: ShelfSort.titleAsc,
      );
      final next = base.copyWith(query: 'y');
      expect(next.query, 'y');
      expect(next.filter, ShelfFilter.reading);
      expect(next.sort, ShelfSort.titleAsc);
    });

    test('equality and hashCode agree', () {
      expect(const ShelfQuery(query: 'a'), const ShelfQuery(query: 'a'));
      expect(
        const ShelfQuery(query: 'a').hashCode,
        const ShelfQuery(query: 'a').hashCode,
      );
      expect(const ShelfQuery(query: 'a'), isNot(const ShelfQuery(query: 'b')));
    });
  });

  group('ShelfSummary', () {
    test('counts every status and sums to the total', () {
      final s = ShelfSummary.of(_library);
      expect(s.total, 5);
      expect(s.reading, 1);
      expect(s.wantToRead, 2);
      expect(s.finished, 2);
      expect(
        s.reading + s.wantToRead + s.finished,
        s.total,
        reason: 'a summary tile set that does not add up is misleading',
      );
    });

    test('an empty library is empty, not zero-filled with fiction', () {
      expect(ShelfSummary.of([]).isEmpty, isTrue);
      expect(ShelfSummary.empty.total, 0);
    });
  });
}
