import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/data/google_books/google_books_book_repository.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'fixtures/static_catalogue.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/book/presentation/screens/book_detail_screen.dart';
import 'package:shelf/features/session/presentation/screens/reading_session_screen.dart';
import 'package:shelf/features/home/presentation/screens/home_screen.dart';
import 'package:shelf/features/profile/presentation/screens/profile_screen.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';
import 'package:shelf/features/shelf/presentation/screens/shelf_screen.dart';
import 'package:shelf/features/shelf/presentation/widgets/search_sheet.dart';
import 'package:shelf/core/constants/app_spacing.dart';
import 'package:shelf/core/theme/app_icons.dart';

/// Application state on the in-memory backend, wired with every repository the
/// local backend has so screens behave as they do on a device.
ShelfState freshState({
  int readingGoal = 12,
  DateTime? now,
  MockBookRepository? bookRepository,
}) => ShelfState(
  shelfRepository: MockShelfRepository(),
  bookRepository: bookRepository ?? MockBookRepository(),
  profile: MockProfileRepository.profile,
  readingGoal: readingGoal,
  sessionRepository: MockReadingSessionRepository(),
  goalRepository: MockReadingGoalRepository(),
  noteRepository: MockBookNoteRepository(),
  bookmarkRepository: MockBookmarkRepository(),
  quoteRepository: MockBookQuoteRepository(),
  reviewRepository: MockBookReviewRepository(),
  nowFn: now == null ? null : () => now,
);

Future<ShelfState> shelving(List<Book> books) async {
  final state = freshState(now: DateTime(2026, 10, 8, 21));
  for (final book in books) {
    await state.addBook(book);
  }
  return state;
}

class _ApiKeyMissingBookRepository extends MockBookRepository {
  @override
  Future<List<Book>> searchBooks(String query) async {
    throw const GoogleBooksException(
      GoogleBooksErrorKind.apiKeyRequired,
      'API key required.',
      statusCode: 429,
    );
  }
}

class _PageCountBookRepository extends MockBookRepository {
  @override
  Future<Book?> getBook(String id) async => Book(
    id: id,
    title: 'Book $id',
    author: 'Author $id',
    coverUrl: '',
    genres: const [],
    totalPages: 240,
  );
}

/// Pumps a single screen inside a fresh [ShelfState].
///
/// No network is used: `Image.network` resolves to its `errorBuilder`
/// fallback immediately under the test HTTP override, so layout and logic are
/// exercised without any I/O.
class _TestApp extends StatelessWidget {
  final ShelfState state;
  final Widget child;

  const _TestApp({required this.state, required this.child});

  @override
  Widget build(BuildContext context) {
    return ShelfScope(
      state: state,
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }
}

Widget _wrap(ShelfState state, Widget child) =>
    _TestApp(state: state, child: child);

/// Scrolls [finder] into view inside any Scrollable ancestor, then taps it.
/// The default test surface is 800x600, so Home's controls sit below the fold.
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  // Settle fully: the callers navigate, and a single pump would leave the push
  // animation half-done.
  await tester.pumpAndSettle();
}

void main() {
  group('SearchSheet -> Add to Shelf', () {
    testWidgets('offers Add to Shelf, then On shelf, and updates the shelf', (
      tester,
    ) async {
      final state = freshState();
      await tester.pumpWidget(_wrap(state, const SearchSheet()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'interior');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // Before adding: the action is offered, not the already-added indicator.
      expect(find.text('Add to Shelf'), findsWidgets);
      expect(find.text('On shelf'), findsNothing);

      await tester.tap(find.text('Add to Shelf').first);
      await tester.pumpAndSettle();

      // After adding: state updated and the label flipped.
      expect(state.bookCount, 1);
      expect(state.wantToReadBooks.length, 1);
      expect(state.bookById('book-001')!.status, ReadingStatus.wantToRead);
      expect(find.text('On shelf'), findsWidgets);
    });

    testWidgets('does not add the same book twice', (tester) async {
      final state = freshState();
      await tester.pumpWidget(_wrap(state, const SearchSheet()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'interior');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add to Shelf').first);
      await tester.pumpAndSettle();
      expect(state.bookCount, 1);

      // The row now shows "On shelf" and tapping it is a no-op.
      await tester.tap(find.text('On shelf').first, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(state.bookCount, 1);
    });

    testWidgets('filters the catalogue by query', (tester) async {
      await tester.pumpWidget(_wrap(freshState(), const SearchSheet()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'silent');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.text('Silent Woods'), findsOneWidget);
      expect(find.text('Design Systems'), findsNothing);
    });

    testWidgets('shows a no-results message for an unmatched query', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(freshState(), const SearchSheet()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'zzzznotfound');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.text('No books match that search'), findsOneWidget);
    });

    testWidgets('shows API key guidance without a useless retry action', (
      tester,
    ) async {
      final state = freshState(bookRepository: _ApiKeyMissingBookRepository());
      await tester.pumpWidget(_wrap(state, const SearchSheet()));
      await tester.enterText(find.byType(TextField), 'dune');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.textContaining('needs your own API key'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('BookDetailScreen status actions', () {
    ShelfBook detailEntry() =>
        ShelfBook(book: MockCatalogue.interiorArchitecture);

    testWidgets('an unshelved book offers Add to Shelf', (tester) async {
      final state = freshState();
      final entry = detailEntry();

      await tester.pumpWidget(_wrap(state, BookDetailScreen(book: entry)));
      await tester.pumpAndSettle();

      expect(find.text('Add to Shelf'), findsOneWidget);
      expect(find.text('Start Reading Session'), findsNothing);

      await tester.tap(find.text('Add to Shelf'));
      await tester.pumpAndSettle();

      expect(state.bookCount, 1);
      expect(find.text('Start Reading Session'), findsOneWidget);
    });

    group('BookDetailScreen page counts', () {
      Book missingPageCountBook() => Book(
        id: 'missing-pages',
        title: 'Missing Pages',
        author: 'Author',
        coverUrl: '',
        genres: const [],
        totalPages: 0,
      );

      testWidgets('catalogue page count is fetched and persisted', (
        tester,
      ) async {
        final state = freshState(bookRepository: _PageCountBookRepository());
        await state.addBook(missingPageCountBook());

        await tester.pumpWidget(
          _wrap(
            state,
            BookDetailScreen(book: ShelfBook(book: missingPageCountBook())),
          ),
        );
        await tester.pumpAndSettle();

        expect(state.bookById('missing-pages')!.totalPages, 240);
        expect(find.text('How many pages?'), findsNothing);
      });

      testWidgets('manual page count is requested when catalogue has none', (
        tester,
      ) async {
        final state = freshState();
        await state.addBook(missingPageCountBook());

        await tester.pumpWidget(
          _wrap(
            state,
            BookDetailScreen(book: ShelfBook(book: missingPageCountBook())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('How many pages?'), findsOneWidget);
        expect(find.text('0 of 0 pages'), findsNothing);
        expect(find.text('Page 0 of 0'), findsNothing);
        await tester.enterText(find.byType(TextField).first, '275');
        await tester.tap(find.text('Save').last);
        await tester.pumpAndSettle();

        expect(state.bookById('missing-pages')!.totalPages, 275);
        expect(find.text('How many pages?'), findsNothing);
      });

      testWidgets('total pages can be edited without changing progress', (
        tester,
      ) async {
        final state = await shelving([MockCatalogue.interiorArchitecture]);
        await state.startReading('book-001');
        await state.updatePage('book-001', 32);

        await tester.pumpWidget(
          _wrap(state, BookDetailScreen(book: detailEntry())),
        );
        await tester.pumpAndSettle();

        expect(find.text('Page 32 of 480'), findsOneWidget);
        expect(find.byType(Slider), findsNothing);
        expect(find.text('Update your page'), findsNothing);

        await scrollAndTap(tester, find.text('Edit total pages'));
        await tester.enterText(find.byType(TextField).last, '500');
        await tester.tap(find.text('Save').last);
        await tester.pumpAndSettle();

        expect(state.bookById('book-001')!.totalPages, 500);
        expect(state.bookById('book-001')!.currentPage, 32);
        expect(find.text('Page 32 of 500'), findsOneWidget);
      });
    });

    testWidgets('Start Reading Session opens the full-page timer', (
      tester,
    ) async {
      final state = await shelving([MockCatalogue.interiorArchitecture]);

      await tester.pumpWidget(
        _wrap(state, BookDetailScreen(book: detailEntry())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start Reading Session'), findsOneWidget);

      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();

      expect(state.readingBooks.length, 1);
      expect(state.wantToReadBooks, isEmpty);
      expect(find.byType(ReadingSessionScreen), findsOneWidget);
      expect(find.text('TIME ELAPSED'), findsOneWidget);
    });

    testWidgets('Mark as Finished appears in the menu above 90%', (
      tester,
    ) async {
      final state = await shelving([MockCatalogue.interiorArchitecture]);
      await state.startReading('book-001');
      await state.updatePage('book-001', 432);

      await tester.pumpWidget(
        _wrap(state, BookDetailScreen(book: detailEntry())),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byTooltip('More actions for Interior Architecture'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mark as Finished'), findsNothing);
      await tester.tapAt(const Offset(20, 200));
      await tester.pumpAndSettle();
      await state.updatePage('book-001', 433);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byTooltip('More actions for Interior Architecture'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as Finished'));
      await tester.pumpAndSettle();

      final book = state.bookById('book-001')!;
      expect(book.status, ReadingStatus.finished);
      expect(book.currentPage, book.totalPages);
      expect(find.text('Read Again'), findsOneWidget);
      expect(find.text('Page 480 of 480'), findsOneWidget);
    });

    testWidgets('a finished book shows completed progress', (tester) async {
      final state = await shelving([MockCatalogue.interiorArchitecture]);
      await state.startReading('book-001');
      await state.finish('book-001');

      await tester.pumpWidget(
        _wrap(state, BookDetailScreen(book: detailEntry())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('Page 480 of 480'), findsOneWidget);
    });
  });

  group('Home reflects the reading book', () {
    testWidgets('empty shelf tells the user nothing is being read', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(freshState(), const HomeScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Start your reading shelf'), findsOneWidget);
      expect(find.text('Add a book'), findsWidgets);
    });

    testWidgets('shows the real reading book and its progress', (tester) async {
      final state = await shelving([MockCatalogue.silentWoods]);
      await state.startReading('book-003');
      await state.updatePage('book-003', 178);

      await tester.pumpWidget(_wrap(state, const HomeScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Silent Woods'), findsWidgets);
      // 178 of 356 == 50%
      expect(find.text('Page 178 of 356 · 50%'), findsOneWidget);
    });

    testWidgets('Log Progress commits the stepped page to state', (
      tester,
    ) async {
      final state = await shelving([MockCatalogue.silentWoods]);
      await state.startReading('book-003');

      await tester.pumpWidget(_wrap(state, const HomeScreen()));
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.text('Log pages manually'));
      await tester.tap(find.byIcon(AppIcons.add).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(state.bookById('book-003')!.currentPage, 1);
    });

    testWidgets('progress cannot be stepped below zero', (tester) async {
      final state = await shelving([MockCatalogue.silentWoods]);
      await state.startReading('book-003');

      await tester.pumpWidget(_wrap(state, const HomeScreen()));
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.text('Log pages manually'));
      await tester.tap(find.byIcon(AppIcons.minus).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(state.bookById('book-003')!.currentPage, 0);
      expect(state.bookById('book-003')!.progressPercent, 0.0);
    });
  });

  group('Shelf categories reflect real status', () {
    Future<void> pumpShelf(WidgetTester tester, ShelfState state) async {
      await tester.pumpWidget(_wrap(state, const ShelfScreen()));
      await tester.pumpAndSettle();
    }

    testWidgets('empty shelf shows its own empty message', (tester) async {
      await pumpShelf(tester, freshState());

      expect(find.text('Your shelf is empty'), findsOneWidget);
      expect(find.textContaining('Tap + to search'), findsOneWidget);
    });

    testWidgets('a Want to Read book shows only under that tab', (
      tester,
    ) async {
      final state = await shelving([MockCatalogue.theLoom]);
      await pumpShelf(tester, state);

      // "All" is the default tab.
      expect(find.text('The Loom'), findsWidgets);

      await tester.tap(find.text('Want to Read'));
      await tester.pumpAndSettle();
      expect(find.text('The Loom'), findsWidgets);

      await tester.tap(find.text('Reading'));
      await tester.pumpAndSettle();
      expect(find.text('The Loom'), findsNothing);
      expect(find.text('No books in "Reading"'), findsOneWidget);
    });

    testWidgets('changing status moves the book between tabs', (tester) async {
      final state = await shelving([MockCatalogue.theLoom]);
      await pumpShelf(tester, state);

      await tester.tap(find.text('Reading'));
      await tester.pumpAndSettle();
      expect(find.text('The Loom'), findsNothing);

      await state.startReading('book-004');
      await tester.pumpAndSettle();
      expect(find.text('The Loom'), findsWidgets);

      await tester.tap(find.text('Want to Read'));
      await tester.pumpAndSettle();
      expect(find.text('The Loom'), findsNothing);
    });

    testWidgets('a source filter shows only books from that source', (
      tester,
    ) async {
      final giftBook = MockCatalogue.theLoom.withAcquisitionDetails(
        source: 'Gift',
        price: null,
        currency: 'USD',
        acquiredDate: null,
      );
      final state = await shelving([giftBook, MockCatalogue.silentWoods]);
      var cleared = false;
      await tester.pumpWidget(
        _wrap(
          state,
          ShelfScreen(
            sourceFilter: 'Gift',
            onClearSourceFilter: () => cleared = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('The Loom'), findsWidgets);
      expect(find.text('Silent Woods'), findsNothing);
      expect(find.text('Source: Gift'), findsOneWidget);

      tester.widget<InputChip>(find.byType(InputChip)).onDeleted!();
      expect(cleared, isTrue);
    });
  });

  group('Profile reflects real state', () {
    testWidgets('empty shelf motivates a first reading session', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(freshState(), const ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Book sources'), findsOneWidget);
      expect(
        find.text(
          'Add where you got your books to see what your library costs.',
        ),
        findsOneWidget,
      );
      expect(find.text('Your first session starts your streak.'), findsWidgets);
      expect(find.text('Read 10 min today'), findsNothing);
      expect(find.text('Edit goal'), findsNothing);
      expect(find.text('INSIGHTS'), findsNothing);
    });

    testWidgets('the daily goal and streak use recorded sessions', (
      tester,
    ) async {
      final state = await shelving([
        MockCatalogue.silentWoods,
        MockCatalogue.theLoom,
      ]);
      await state.startReading('book-003');
      await state.addSession(
        bookId: 'book-003',
        startTime: DateTime(2026, 10, 8, 20),
        endTime: DateTime(2026, 10, 8, 21, 30),
        startPage: 0,
        endPage: 40,
      );

      await tester.pumpWidget(_wrap(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('90 minutes · goal met'), findsOneWidget);
      expect(find.textContaining('of 20'), findsNothing);
    });

    testWidgets('a streak is derived from real reading days', (tester) async {
      final state = await shelving([MockCatalogue.silentWoods]);
      await state.startReading('book-003');
      for (final day in [6, 7, 8]) {
        await state.addSession(
          bookId: 'book-003',
          startTime: DateTime(2026, 10, day, 20),
          endTime: DateTime(2026, 10, day, 21),
          startPage: 0,
          endPage: 10,
        );
      }

      await tester.pumpWidget(_wrap(state, const ProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('3-day streak'), findsOneWidget);
      expect(find.text('60 minutes · goal met'), findsOneWidget);
    });

    testWidgets('source rows open the matching shelf filter', (tester) async {
      final giftBook = MockCatalogue.theLoom.withAcquisitionDetails(
        source: 'Gift',
        price: null,
        currency: 'USD',
        acquiredDate: null,
      );
      final state = await shelving([giftBook]);
      String? selectedSource;

      await tester.pumpWidget(
        _wrap(
          state,
          ProfileScreen(onSourceSelected: (source) => selectedSource = source),
        ),
      );
      await tester.pumpAndSettle();

      final giftSource = find.text('Gift');
      await tester.ensureVisible(giftSource);
      await tester.pumpAndSettle();
      await tester.tap(giftSource);

      expect(selectedSource, 'Gift');
    });

    testWidgets('routes to reading history and goals', (tester) async {
      await tester.pumpWidget(
        _wrap(
          freshState(now: DateTime(2026, 10, 8, 21)),
          const ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.text('Reading goals'));
      expect(find.text('Reading Goals'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.text('Reading history'));
      expect(find.text('Reading History'), findsOneWidget);
    });
  });

  group('Settings', () {
    testWidgets('every row does something real', (tester) async {
      await tester.pumpWidget(_wrap(freshState(), const SettingsScreen()));
      await tester.pumpAndSettle();

      // Appearance
      for (final option in ['Light', 'Dark', 'System']) {
        expect(find.text(option), findsOneWidget, reason: option);
      }
      // Reading goals route to the real editor.
      expect(find.text('Reading goals'), findsOneWidget);
      // About is present and states where data lives.
      expect(find.text('ABOUT'), findsOneWidget);
      expect(find.textContaining('On this device'), findsOneWidget);
    });

    testWidgets('the ABOUT rows respect the screen inset', (tester) async {
      // Regression: these rows used to render in a Column with no horizontal
      // padding while every neighbouring section carries AppSpacing.screenPadding,
      // so they ran flush to the edge and the right-aligned values were clipped.
      // Asserting "inside the screen" is too weak — an un-padded row still ends
      // exactly at the right edge — so the exact inset is checked.
      await tester.pumpWidget(_wrap(freshState(), const SettingsScreen()));
      await tester.pumpAndSettle();

      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      // Rows sit in an inset-grouped cell: the screen margin, then the
      // cell's own text inset.
      final contentInset =
          (width > 680 ? (width - 680) / 2 : 0) +
          AppSpacing.screenPadding +
          AppSpacing.lg;

      expect(
        tester.getTopLeft(find.text('Books on your shelf')).dx,
        contentInset,
        reason: 'label must align with the constrained content frame',
      );
      expect(
        tester.getTopRight(find.text('On this device')).dx,
        width - contentInset,
        reason: 'right-aligned value must stop short of the screen edge',
      );
    });

    testWidgets('the goals screen can set a real goal', (tester) async {
      final state = freshState();
      await tester.pumpWidget(_wrap(state, const SettingsScreen()));
      await tester.pumpAndSettle();

      await scrollAndTap(tester, find.text('Reading goals'));
      expect(find.text('No goals set yet'), findsOneWidget);

      await tester.tap(find.text('Set a goal'));
      await tester.pumpAndSettle();

      // The sheet opened blank: a new goal must not arrive with a target
      // somebody else chose.
      expect(find.text('Reading goal'), findsOneWidget);
      expect(find.text('Enter a whole number.'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '12');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set goal'));
      await tester.pumpAndSettle();

      expect(find.text('Books per year'), findsWidgets);
      expect(find.textContaining('/ 12 books'), findsOneWidget);
    });

    testWidgets('a goal target below 1 is refused', (tester) async {
      final state = freshState();
      await tester.pumpWidget(_wrap(state, const SettingsScreen()));
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text('Reading goals'));
      await scrollAndTap(tester, find.text('Set a goal'));

      await tester.enterText(find.byType(TextField).first, '0');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set goal'));
      await tester.pumpAndSettle();

      expect(find.text('Choose a target of at least 1.'), findsOneWidget);
    });

    testWidgets('appearance selection writes to shared state', (tester) async {
      final state = freshState();
      await tester.pumpWidget(_wrap(state, const SettingsScreen()));
      await tester.pumpAndSettle();

      expect(state.appearance, AppAppearance.light);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(state.appearance, AppAppearance.dark);

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();

      expect(state.appearance, AppAppearance.system);
      expect(state.appearance.themeMode, ThemeMode.system);
    });

    testWidgets('no dead rows remain in Settings', (tester) async {
      await tester.pumpWidget(_wrap(freshState(), const SettingsScreen()));
      await tester.pumpAndSettle();

      // Rows removed in Phase 1B because they had no implementation.
      expect(find.text('Notifications'), findsNothing);
      expect(find.text('Data & Export'), findsNothing);
      expect(find.text('About'), findsNothing);
    });
  });
}
