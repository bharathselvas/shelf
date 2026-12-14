import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/domain/models/reading_session.dart';

/// A fixed instant, so nothing in these tests depends on wall-clock time.
final _start = DateTime.utc(2026, 10, 7, 21, 32);

ReadingSession _session({
  String id = 's1',
  String bookId = 'b1',
  DateTime? startedAt,
  DateTime? endedAt,
  int startPage = 120,
  int endPage = 147,
}) => ReadingSession(
  id: id,
  bookId: bookId,
  startedAt: startedAt ?? _start,
  endedAt: endedAt ?? _start.add(const Duration(minutes: 41)),
  startPage: startPage,
  endPage: endPage,
);

void main() {
  group('valid session', () {
    test('keeps the values it was given', () {
      final session = _session();
      expect(session.id, 's1');
      expect(session.bookId, 'b1');
      expect(session.startedAt, _start);
      expect(session.endedAt, _start.add(const Duration(minutes: 41)));
      expect(session.startPage, 120);
      expect(session.endPage, 147);
    });

    test('is an immutable historical record', () {
      final session = _session();
      // Building other sessions never rewrites an existing one: a completed
      // session keeps reporting its own page range regardless of what the
      // reader goes on to do.
      _session(id: 's2', startPage: 400, endPage: 500);
      expect(session.startPage, 120);
      expect(session.endPage, 147);
      expect(session.pagesRead, 27);
    });
  });

  group('derived values', () {
    test('pagesRead is endPage - startPage', () {
      expect(_session(startPage: 182, endPage: 207).pagesRead, 25);
      expect(_session(startPage: 0, endPage: 1).pagesRead, 1);
    });

    test('duration is endedAt - startedAt', () {
      final session = _session(
        startedAt: _start,
        endedAt: _start.add(const Duration(minutes: 41, seconds: 30)),
      );
      expect(session.duration, const Duration(minutes: 41, seconds: 30));
    });

    test('a zero-page session reports zero pages, not a negative count', () {
      final session = _session(startPage: 207, endPage: 207);
      expect(session.pagesRead, 0);
      expect(session.duration, greaterThan(Duration.zero));
    });

    test('a very long session is still just a long duration', () {
      final long = _session(
        startedAt: _start,
        endedAt: _start.add(const Duration(days: 3, hours: 4)),
      );
      expect(long.duration, const Duration(days: 3, hours: 4));
      expect(long.pagesRead, 27);
    });
  });

  group('invalid sessions are rejected at construction', () {
    test('endedAt must be strictly after startedAt', () {
      expect(
        () => _session(endedAt: _start),
        throwsA(isA<ArgumentError>()),
        reason: 'zero-length sessions must be nudged by the caller',
      );
    });

    test('endedAt before startedAt is rejected', () {
      expect(
        () => _session(endedAt: _start.subtract(const Duration(minutes: 1))),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('endPage below startPage is rejected', () {
      expect(
        () => _session(startPage: 147, endPage: 146),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('negative startPage is rejected', () {
      expect(
        () => _session(startPage: -1, endPage: 10),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('negative endPage is rejected', () {
      expect(
        () => _session(startPage: 0, endPage: -1),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('an empty id is rejected', () {
      expect(() => _session(id: '   '), throwsA(isA<ArgumentError>()));
    });

    test('an empty bookId is rejected', () {
      expect(() => _session(bookId: ''), throwsA(isA<ArgumentError>()));
    });
  });

  group('boundary values', () {
    test('page zero is a valid start and end', () {
      final session = _session(startPage: 0, endPage: 0);
      expect(session.pagesRead, 0);
      expect(session.startPage, 0);
    });

    test(
      'startPage == endPage is legal (reader looked but did not advance)',
      () {
        expect(_session(startPage: 88, endPage: 88).pagesRead, 0);
      },
    );

    test('a single microsecond session is valid', () {
      final session = _session(
        startedAt: _start,
        endedAt: _start.add(const Duration(microseconds: 1)),
      );
      expect(session.duration, const Duration(microseconds: 1));
    });
  });
}
