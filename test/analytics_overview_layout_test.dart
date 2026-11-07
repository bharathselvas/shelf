import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

Book _book(String id) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction'],
  totalPages: 320,
);

ShelfBook _entry(String id, {ReadingStatus status = ReadingStatus.reading}) =>
    ShelfBook(book: _book(id), status: status);

/// A screen with real data behind all four OVERVIEW stats.
///
/// `BOOKS FINISHED` only renders a number when a book is actually finished, so
/// one finished and one reading entry is the minimum for all four to be
/// populated.
Future<ShelfState> _populated() async {
  final now = DateTime(2026, 10, 8, 21);
  final sessions = MockReadingSessionRepository();
  final state = ShelfState(
    shelfRepository: MockShelfRepository(
      seed: [
        _entry('b1'),
        _entry('b2', status: ReadingStatus.finished),
      ],
    ),
    bookRepository: MockBookRepository(),
    profile: MockProfileRepository.profile,
    sessionRepository: sessions,
    nowFn: () => now.toUtc(),
  );
  await state.init();
  await sessions.addSession(
    ReadingSession(
      id: 's1',
      bookId: 'b1',
      startedAt: DateTime(2026, 10, 8, 19).toUtc(),
      endedAt: DateTime(2026, 10, 8, 20).toUtc(),
      startPage: 10,
      endPage: 60,
    ),
  );
  return state;
}

Widget _wrap(ShelfState state) => ShelfScope(
  state: state,
  child: const MaterialApp(home: Scaffold(body: AnalyticsScreen())),
);

Future<void> _pumpAt(
  WidgetTester tester,
  ShelfState state, {
  required double textScale,
  double width = 1080,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.reset);

  // `MaterialApp` builds its own MediaQuery from the view, so an outer
  // MediaQuery would be shadowed and the scale would silently not apply. The
  // view-level factor is the one the whole app actually reads.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(_wrap(state));
  await tester.pumpAndSettle();
}

void main() {
  // Regression: the four OVERVIEW stat columns were a single `Row` of
  // `Expanded`s whose value and label were each wrapped in
  // `FittedBox(fit: BoxFit.scaleDown)`. That silenced every overflow, but at
  // 200% text scale it also squeezed the text back down to fit — silently
  // cancelling the accessibility setting the reader had just turned on. The fix
  // reflows the stats onto a second row instead.
  //
  // The observable is *painted* size, not layout size. `FittedBox` lays its
  // child out at the full scaled size and then applies a transform to fit, so
  // the child's layout box is identical either way — only the transform differs.
  // `getTopLeft`/`getBottomRight` resolve through the transform chain, so their
  // separation measures what the reader actually sees. Card height is not a
  // valid signal: it grows under any text scaling, reflowed or not.
  group('Analytics OVERVIEW honours the reader\'s text scale', () {
    /// The on-screen size of [label] after any scaling transform.
    Size paintedSize(WidgetTester tester, String label) {
      final box = tester.getRect(find.text(label));
      return box.size;
    }

    testWidgets('renders stat labels at the requested text scale, not shrunk', (
      tester,
    ) async {
      await _pumpAt(tester, await _populated(), textScale: 1.0);
      final normal = paintedSize(tester, 'BOOKS FINISHED');

      await _pumpAt(tester, await _populated(), textScale: 2.0);
      final doubled = paintedSize(tester, 'BOOKS FINISHED');

      expect(
        doubled.width,
        closeTo(normal.width * 2, normal.width * 0.15),
        reason:
            'the label must paint at roughly 2x. A shrunken width means a '
            'FittedBox is scaling the text back down and cancelling the '
            'accessibility setting',
      );
    });

    testWidgets('renders stat values at the requested text scale, not shrunk', (
      tester,
    ) async {
      await _pumpAt(tester, await _populated(), textScale: 1.0);
      final normal = paintedSize(tester, '50');

      await _pumpAt(tester, await _populated(), textScale: 2.0);
      final doubled = paintedSize(tester, '50');

      expect(
        doubled.height,
        greaterThan(normal.height * 1.6),
        reason: 'the value must paint larger at 200%, not be scaled back down',
      );
    });

    testWidgets('keeps every stat visible at 200% text scale', (tester) async {
      await _pumpAt(tester, await _populated(), textScale: 2.0);

      for (final label in [
        'PAGES READ',
        'READING TIME',
        'SESSIONS',
        'BOOKS FINISHED',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '$label must survive');
      }
    });

    testWidgets('raises no overflow exception at 200% text scale', (
      tester,
    ) async {
      await _pumpAt(tester, await _populated(), textScale: 2.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays the four stats out in one row at normal text scale', (
      tester,
    ) async {
      // The approved default appearance is unchanged: four across, on one line.
      await _pumpAt(tester, await _populated(), textScale: 1.0);

      final labels = [
        'PAGES READ',
        'READING TIME',
        'SESSIONS',
        'BOOKS FINISHED',
      ];
      final tops = <double>{};
      for (final label in labels) {
        tops.add(tester.getTopLeft(find.text(label)).dy);
      }
      expect(
        tops,
        hasLength(1),
        reason: 'all four labels should share a baseline at 100% text scale',
      );
    });
  });

  // Found on-device at 200% text scale: the period selector gave each of its
  // five segments a fifth of the row, which was narrower than the word
  // "Month". Flutter broke the word mid-word ("This Mont h") and the selected
  // pill's text spilled out of its own background.
  group('Analytics period selector at larger text scales', () {
    testWidgets('never breaks a period label mid-word', (tester) async {
      await _pumpAt(tester, await _populated(), textScale: 2.0);

      for (final label in [
        'Today',
        'This Week',
        'This Month',
        'This Year',
        'All Time',
      ]) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: '$label must be present');

        // A label broken across lines is much taller than one line of text.
        final size = tester.getSize(finder);
        final painter = TextPainter(
          text: TextSpan(text: label, style: const TextStyle(fontSize: 13)),
          textDirection: TextDirection.ltr,
          textScaler: const TextScaler.linear(2.0),
        )..layout();
        expect(
          size.height,
          lessThan(painter.height * 1.6),
          reason:
              '"$label" is wrapped or clipped, which means the segment is '
              'narrower than the word itself',
        );
      }
    });

    testWidgets('keeps every period reachable at 200% text scale', (
      tester,
    ) async {
      await _pumpAt(tester, await _populated(), textScale: 2.0);
      expect(find.text('This Month'), findsOneWidget);
      expect(find.text('All Time'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the periods in one row at normal text scale', (
      tester,
    ) async {
      await _pumpAt(tester, await _populated(), textScale: 1.0);

      final tops = <double>{};
      for (final label in ['Today', 'This Week', 'This Month', 'This Year']) {
        tops.add(tester.getTopLeft(find.text(label)).dy);
      }
      expect(
        tops,
        hasLength(1),
        reason: 'the approved layout is a single row of periods',
      );
    });

    testWidgets('packs the periods onto a few rows rather than one per row', (
      tester,
    ) async {
      // Regression: in a `Wrap`, a `Container` with an alignment expands to
      // fill the width it is offered, so every segment went full width and
      // each label ended up alone on its own line — a five-option control
      // turned into a tall column. The segments must keep their natural width
      // so the labels pack.
      // 400dp: wide enough that the five labels cannot share one row (so the
      // wrap path is exercised), but a realistic phone width. The device this
      // was found on is 354dp wide.
      await _pumpAt(tester, await _populated(), textScale: 1.0, width: 400);

      final rows = <double>{};
      for (final label in ['Today', 'This Week', 'This Month', 'This Year']) {
        rows.add(tester.getTopLeft(find.text(label)).dy);
      }
      expect(
        rows.length,
        lessThan(4),
        reason:
            'the periods must share rows; one label per row means the '
            'segments are being stretched to full width',
      );
    });
  });

  // Two further narrow-layout defects were found by rendering this screen at
  // 400dp — the width of the device the work was verified on is 354dp.
  group('Analytics at narrow widths', () {
    testWidgets('raises no overflow exception at 400dp', (tester) async {
      await _pumpAt(tester, await _populated(), textScale: 1.0, width: 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('raises no overflow exception at 400dp with 200% text', (
      tester,
    ) async {
      await _pumpAt(tester, await _populated(), textScale: 2.0, width: 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('raises no overflow exception at 360dp', (tester) async {
      await _pumpAt(tester, await _populated(), textScale: 1.0, width: 360);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the genre and length cards side by side when they fit', (
      tester,
    ) async {
      // The approved wide layout: two cards sharing a row.
      await _pumpAt(tester, await _populated(), textScale: 1.0, width: 1080);

      final genres = tester.getRect(find.text('TOP GENRES'));
      final lengths = tester.getRect(find.text('BOOK LENGTHS'));
      expect(
        lengths.top,
        genres.top,
        reason: 'both cards should be on the same row when there is room',
      );
    });

    testWidgets('stacks the genre and length cards when they do not fit', (
      tester,
    ) async {
      // Forced into two equal columns on a narrow phone, each card was left
      // with about 124dp of content and the "Short (<250p)" rows overflowed.
      await _pumpAt(tester, await _populated(), textScale: 1.0, width: 400);

      final genres = tester.getRect(find.text('TOP GENRES'));
      final lengths = tester.getRect(find.text('BOOK LENGTHS'));
      expect(
        lengths.top,
        greaterThan(genres.top),
        reason: 'the cards must stack rather than be squeezed side by side',
      );
    });

    testWidgets('does not truncate the period labels', (tester) async {
      // Regression: the segments were sized from a measurement taken with the
      // lighter weight, so the *selected* segment — rendered in the bolder
      // weight — was a fraction too wide for its own box and every label
      // ellipsized to "Tod..." and "This Mo...".
      // 354dp is the width of the device this was found on.
      await _pumpAt(tester, await _populated(), textScale: 1.0, width: 354);

      for (final label in ['Today', 'This Week', 'This Month', 'This Year']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: '$label must be present');

        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final rendered = tester.getSize(finder);

        expect(
          rendered.width,
          greaterThanOrEqualTo(painter.width - 0.5),
          reason:
              '"$label" is narrower than it needs to be, so it is being '
              'ellipsized',
        );
      }
    });
  });
}
