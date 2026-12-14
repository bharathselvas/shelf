import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';
import 'package:shelf/features/book/presentation/screens/book_detail_screen.dart';
import 'package:shelf/features/goals/presentation/screens/goals_screen.dart';
import 'package:shelf/features/home/presentation/screens/home_screen.dart';
import 'package:shelf/features/profile/presentation/screens/profile_screen.dart';
import 'package:shelf/features/quotes/presentation/screens/quotes_screen.dart';
import 'package:shelf/features/session/presentation/screens/reading_history_screen.dart';
import 'package:shelf/features/session/presentation/screens/reading_session_screen.dart';
import 'package:shelf/features/session/presentation/widgets/session_editor_form.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';
import 'package:shelf/features/shelf/presentation/widgets/search_sheet.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

/// A library with deliberately awkward content: a very long title, a long
/// author, a book with no page count, and a long note.
Book _book(String id, {String? title, String? author, int? pages}) => Book(
  id: id,
  title: title ?? 'Book $id',
  author: author ?? 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction', 'Science fiction', 'Mystery'],
  totalPages: pages,
  synopsis:
      'A synopsis that runs on for a while, so that a text layout has '
      'something substantial to lay out and wrap.',
);

ShelfBook _entry(
  String id, {
  ReadingStatus status = ReadingStatus.reading,
  int? pages,
  int currentPage = 0,
  String? title,
}) => ShelfBook(
  book: _book(id, pages: pages, title: title),
  status: status,
  currentPage: currentPage,
);

Future<ShelfState> _populated() async {
  final now = DateTime(2026, 10, 8, 21);
  final sessions = MockReadingSessionRepository();
  final state = ShelfState(
    shelfRepository: MockShelfRepository(
      seed: [
        _entry(
          'b1',
          pages: 320,
          currentPage: 100,
          title:
              'Atomic Habits: An Easy and Proven Way to Build Good Habits '
              'and Break Bad Ones',
        ),
        _entry('b2', status: ReadingStatus.finished, pages: 412),
        _entry('b3', status: ReadingStatus.wantToRead),
        _entry(
          'b4',
          status: ReadingStatus.wantToRead,
          title: 'A Really Quite Extraordinarily Long Title That Goes On',
        ),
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

Widget _wrap(ShelfState state, Widget child) => ShelfScope(
  state: state,
  child: MaterialApp(home: Scaffold(body: child)),
);

/// Every screen, with the arguments each needs.
List<(String, Widget Function(ShelfState))> _screens() => [
  ('Home', (s) => const HomeScreen()),
  ('Shelf', (s) => const ShelfScreen()),
  ('Quotes', (s) => const QuotesScreen()),
  ('Analytics', (s) => const AnalyticsScreen()),
  ('Profile', (s) => const ProfileScreen()),
  ('Settings', (s) => const SettingsScreen()),
  ('Reading history', (s) => const ReadingHistoryScreen()),
  (
    'Active reading session',
    (s) => ReadingSessionScreen(bookId: s.allBooks.first.id),
  ),
  ('Goals', (s) => const GoalsScreen()),
  ('Book detail', (s) => BookDetailScreen(book: s.allBooks.first)),
  ('Search sheet', (s) => const SearchSheet()),
  (
    'Session editor',
    (s) => SessionEditorForm(
      books: [
        for (final entry in s.allBooks) (id: entry.id, title: entry.title),
      ],
      nowLocal: s.nowLocal,
      onSubmit: ({
        required bookId,
        required startTime,
        required endTime,
        required startPage,
        required endPage,
      }) async => null,
    ),
  ),
];

/// A sweep of every screen at the narrowest realistic width and at a large
/// text scale.
///
/// This exists because layout bugs of this kind are invisible in a code
/// review and invisible in a widget test that only asserts a widget exists.
/// They only show up when the screen is actually laid out at the size and
/// text scale where they occur — and they then throw during layout, which a
/// test can catch.
///
/// 354dp is the width of the device this was verified on. 400dp is a slightly
/// more forgiving phone. The text scales are the ones Android offers.
void main() {
  group('no screen overflows at narrow widths or large text scales', () {
    for (final (name, build) in _screens()) {
      for (final width in [354.0, 400.0]) {
        for (final textScale in [1.0, 1.5, 2.0]) {
          testWidgets('$name at ${width.toInt()}dp, ${textScale}x text', (
            tester,
          ) async {
            tester.view.devicePixelRatio = 1.0;
            tester.view.physicalSize = Size(width, 2400);
            addTearDown(tester.view.reset);
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );

            // The default handler swallows the details of *which* widget
            // overflowed, so they are captured here and reported in the
            // failure message.
            final overflows = <FlutterErrorDetails>[];
            final previous = FlutterError.onError;
            FlutterError.onError = overflows.add;

            final state = await _populated();
            if (name == 'Active reading session') {
              await state.startReadingSession(state.allBooks.first.id);
            }
            await tester.pumpWidget(_wrap(state, build(state)));
            await tester.pumpAndSettle();

            FlutterError.onError = previous;
            tester.takeException();

            expect(
              overflows.where((d) => '${d.exception}'.contains('overflowed')),
              isEmpty,
              reason:
                  '$name overflowed at ${width.toInt()}dp / ${textScale}x: '
                  '${overflows.isEmpty ? '' : overflows.first.context}',
            );
          });
        }
      }
    }
  });

  // The shelf's filter tabs and the sort control do not fit on a 354dp phone.
  // The tab strip scrolls, but a label clipped by the scroll edge read as a
  // broken word ("Fir") sitting flush against "Sort".
  group('the shelf filter strip reads as scrollable, not broken', () {
    testWidgets('separates the tab strip from the sort control', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(354, 2400);
      addTearDown(tester.view.reset);
      final state = await _populated();
      await tester.pumpWidget(_wrap(state, const ShelfScreen()));
      await tester.pumpAndSettle();

      final tabs = tester.getRect(find.text('All'));
      final sort = tester.getRect(find.text('Sort'));

      expect(
        sort.left,
        greaterThan(tabs.right),
        reason: 'the sort control must not sit on top of the tab strip',
      );
    });

    testWidgets('keeps the whole tab strip inside the screen', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(354, 2400);
      addTearDown(tester.view.reset);
      final state = await _populated();
      await tester.pumpWidget(_wrap(state, const ShelfScreen()));
      await tester.pumpAndSettle();

      // The strip scrolls, so its content may extend past the viewport, but
      // the scroll view itself must not overflow the screen.
      expect(tester.takeException(), isNull);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Sort'), findsOneWidget);
    });
  });

  group('Shelf adapts its book grid to available width', () {
    for (final (width, expectedColumns) in [(400.0, 3), (1000.0, 5)]) {
      testWidgets('$expectedColumns columns at ${width.toInt()}dp', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = Size(width, 1200);
        addTearDown(tester.view.reset);
        final state = await _populated();
        await tester.pumpWidget(_wrap(state, const ShelfScreen()));
        await tester.pumpAndSettle();

        final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, expectedColumns);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Shelf scrolls without overflow in a short landscape window', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(990, 443);
    addTearDown(tester.view.reset);
    final state = await _populated();
    await tester.pumpWidget(_wrap(state, const ShelfScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(CustomScrollView), findsOneWidget);
  });
}
