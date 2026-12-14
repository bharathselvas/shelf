import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/book/presentation/screens/book_detail_screen.dart';
import 'package:shelf/features/home/presentation/screens/home_screen.dart';
import 'package:shelf/features/session/presentation/screens/reading_history_screen.dart';
import 'package:shelf/features/session/presentation/widgets/reading_session_panel.dart';
import 'package:shelf/features/session/presentation/widgets/session_history_list.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

Book _book(String id, {int? totalPages = 320}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: '',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

ShelfBook _entry(
  String id, {
  ReadingStatus status = ReadingStatus.reading,
  int currentPage = 0,
  int? totalPages = 320,
}) => ShelfBook(
  book: _book(id, totalPages: totalPages),
  status: status,
  currentPage: currentPage,
);

void main() {
  late DateTime now;
  late MockReadingSessionRepository sessions;
  late ShelfState state;

  Future<void> build([List<ShelfBook>? library]) async {
    now = DateTime.utc(2026, 10, 7, 22, 32);
    sessions = MockReadingSessionRepository();
    state = ShelfState(
      shelfRepository: MockShelfRepository(seed: library ?? const []),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: sessions,
      nowFn: () => now,
    );
    await state.init();
  }

  Widget wrapWidget(Widget child) => ShelfScope(
    state: state,
    child: MaterialApp(home: child),
  );

  /// Pumps [child] on a surface tall enough that the session panel and the
  /// screens that embed it are on-screen — the default 800x600 test viewport
  /// puts them below the fold, and an off-screen tap silently misses.
  Future<void> pumpTall(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrapWidget(child));
    await tester.pumpAndSettle();
  }

  /// Starts a session for [bookId], advances the clock and moves the page, the
  /// way a reader would.
  Future<void> recordSession(String bookId, int toPage, int minutes) async {
    await state.startReadingSession(bookId);
    now = now.add(Duration(minutes: minutes));
    await state.updatePage(bookId, toPage);
    await state.endReadingSession();
  }

  group('ReadingSessionPanel', () {
    testWidgets('offers to start a session for a book being read', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 120)]);
      await pumpTall(tester, Scaffold(body: ReadingSessionPanel(bookId: 'b1')));

      expect(find.text('Start Reading Session'), findsOneWidget);
      expect(find.text('Reading now'), findsNothing);
      expect(find.text('End Session'), findsNothing);
    });

    testWidgets('shows the open session with live progress and offers End', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 120)]);
      await pumpTall(tester, Scaffold(body: ReadingSessionPanel(bookId: 'b1')));

      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();
      expect(state.activeSession, isNotNull);
      expect(find.text('Reading session'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      now = now.add(const Duration(minutes: 41));
      await state.updatePage('b1', 147);
      await tester.pumpAndSettle();

      expect(find.text('27 pages'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Reading now'), findsOneWidget);
      expect(find.text('Started at'), findsOneWidget);
      expect(find.text('Current page'), findsOneWidget);
      expect(find.text('147'), findsOneWidget);
      expect(find.text('27 pages'), findsOneWidget);
      expect(find.text('End Session'), findsOneWidget);
      expect(find.text('Start Reading Session'), findsNothing);
    });

    testWidgets('the full-page timer advances from the session timestamp', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 120)]);
      await pumpTall(tester, Scaffold(body: ReadingSessionPanel(bookId: 'b1')));

      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();
      expect(find.text('00:00'), findsOneWidget);

      now = now.add(const Duration(seconds: 7));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:07'), findsOneWidget);
    });

    testWidgets('ending from the panel records the session', (tester) async {
      await build([_entry('b1', currentPage: 120)]);
      await pumpTall(tester, Scaffold(body: ReadingSessionPanel(bookId: 'b1')));

      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 41));
      await state.updatePage('b1', 147);
      await tester.pumpAndSettle();

      await tester.tap(find.text('End Session'));
      await tester.pumpAndSettle();

      // Confirm the page in the "Ended on page" sheet.

      await tester.tap(find.text('Save session'));

      await tester.pumpAndSettle();

      final stored = await sessions.recentSessions();
      expect(stored, hasLength(1));
      expect(stored.single.pagesRead, 27);
      expect(stored.single.duration, const Duration(minutes: 41));
      // Back to the idle affordance, with no session left open.
      expect(state.activeSession, isNull);
      expect(find.text('Start Reading Session'), findsOneWidget);
      expect(find.text('End Session'), findsNothing);

      expect(find.text('Reading session saved to history'), findsOneWidget);
    });

    testWidgets('blocks a second session and says which book holds it', (
      tester,
    ) async {
      await build([_entry('b1'), _entry('b2')]);
      await pumpTall(
        tester,
        Scaffold(
          body: Column(
            children: [
              ReadingSessionPanel(bookId: 'b1'),
              ReadingSessionPanel(bookId: 'b2'),
            ],
          ),
        ),
      );

      await tester.tap(find.text('Start Reading Session').first);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      // b2's control is disabled and explains why.
      expect(
        find.text('End the session for "Book b1" before starting another.'),
        findsOneWidget,
      );
      expect(state.activeSession!.bookId, 'b1');
      expect(find.text('Reading now'), findsOneWidget);
    });

    testWidgets('renders nothing for a FINISHED book', (tester) async {
      await build([
        _entry('b1', status: ReadingStatus.finished, currentPage: 320),
      ]);
      await pumpTall(tester, Scaffold(body: ReadingSessionPanel(bookId: 'b1')));

      expect(find.text('Start Reading Session'), findsNothing);
      expect(find.text('Reading now'), findsNothing);
      expect(find.byType(ReadingSessionPanel), findsOneWidget);
    });

    testWidgets('renders nothing for a book that is not on the shelf', (
      tester,
    ) async {
      await build([_entry('b1')]);
      await pumpTall(
        tester,
        Scaffold(body: ReadingSessionPanel(bookId: 'ghost')),
      );
      expect(find.text('Start Reading Session'), findsNothing);
    });

    testWidgets('renders nothing when the backend has no session storage', (
      tester,
    ) async {
      state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
      );
      await state.init();
      await pumpTall(tester, Scaffold(body: ReadingSessionPanel(bookId: 'b1')));
      expect(find.text('Start Reading Session'), findsNothing);
      expect(find.text('Reading now'), findsNothing);
    });
  });

  group('HomeScreen', () {
    testWidgets('offers a session control for the current book', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 42)]);
      await pumpTall(tester, const HomeScreen());

      expect(find.text('Start Reading Session'), findsOneWidget);

      await tester.ensureVisible(find.text('Start Reading Session'));
      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();
      expect(state.activeSession, isNotNull);
      expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
        isTrue,
      );
      expect(find.byType(BookDetailScreen), findsNothing);
      expect(find.text('Reading session'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('End Session'), findsOneWidget);
    });

    testWidgets('says nothing is being read when no book is current', (
      tester,
    ) async {
      await build([_entry('b1', status: ReadingStatus.wantToRead)]);
      await pumpTall(tester, const HomeScreen());

      expect(find.text('What are you reading?'), findsOneWidget);
      expect(find.text('Start Reading Session'), findsNothing);
    });
  });

  group('BookDetailScreen', () {
    testWidgets('exposes the session control and the book history', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 182)]);
      await recordSession('b1', 207, 41);

      await pumpTall(
        tester,
        BookDetailScreen(book: _entry('b1', currentPage: 207)),
      );

      expect(find.text('Start Reading Session'), findsOneWidget);
      expect(find.text('READING HISTORY'), findsOneWidget);
      expect(find.text('Pages 182 → 207'), findsOneWidget);
      expect(find.text('25 pages · 41 min'), findsOneWidget);
      // The per-book statistics block, with the real totals.
      expect(find.text('BOOK STATISTICS'), findsOneWidget);
      expect(find.text('PAGES READ'), findsOneWidget);
      expect(find.text('41 min'), findsWidgets);
    });

    testWidgets('hides the history section when the book has none', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 10)]);
      await pumpTall(
        tester,
        BookDetailScreen(book: _entry('b1', currentPage: 10)),
      );

      expect(find.text('READING HISTORY'), findsNothing);
      expect(find.text('Start Reading Session'), findsOneWidget);
    });

    testWidgets('shows the history again after a session is ended here', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 100)]);
      await pumpTall(
        tester,
        BookDetailScreen(book: _entry('b1', currentPage: 100)),
      );
      expect(find.text('READING HISTORY'), findsNothing);

      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 30));
      await state.updatePage('b1', 130);
      await tester.pumpAndSettle();
      await tester.tap(find.text('End Session'));
      await tester.pumpAndSettle();
      // Confirm the page in the "Ended on page" sheet.
      await tester.tap(find.text('Save session'));
      await tester.pumpAndSettle();

      expect(find.text('READING HISTORY'), findsOneWidget);
      expect(find.text('Pages 100 → 130'), findsOneWidget);
      expect(find.text('30 pages · 30 min'), findsOneWidget);
    });
  });

  group('logging pages during a session', () {
    testWidgets('the stepper and the Ended-on-page sheet save the page', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 100)]);
      await pumpTall(
        tester,
        BookDetailScreen(book: _entry('b1', currentPage: 100)),
      );
      await tester.tap(find.text('Start Reading Session'));
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 20));

      // Live: + on the session screen moves the current page.
      await tester.tap(find.bySemanticsLabel('Next page').first);
      await tester.pumpAndSettle();
      expect(state.bookById('b1')!.currentPage, 101);

      // On End: the sheet starts at the logged page and can move on.
      await tester.tap(find.text('End Session'));
      await tester.pumpAndSettle();
      expect(find.text('1 page this session'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Next page').last);
      await tester.pumpAndSettle();
      expect(find.text('2 pages this session'), findsOneWidget);
      await tester.tap(find.text('Save session'));
      await tester.pumpAndSettle();

      expect(state.activeSession, isNull);
      expect(state.bookById('b1')!.currentPage, 102);
      expect(find.text('Pages 100 → 102'), findsOneWidget);
    });
  });

  group('ReadingHistoryScreen', () {
    testWidgets('shows an empty state rather than placeholder rows', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 10)]);
      await pumpTall(tester, const ReadingHistoryScreen());

      expect(find.text('Reading History'), findsOneWidget);
      expect(find.textContaining('No reading sessions yet'), findsOneWidget);
      expect(find.textContaining('Pages'), findsNothing);
    });

    testWidgets('lists real sessions across books, newest first', (
      tester,
    ) async {
      await build([
        _entry('b1', currentPage: 182),
        _entry('b2', currentPage: 5),
      ]);
      await recordSession('b1', 207, 41);
      await recordSession('b2', 30, 20);
      await recordSession('b1', 240, 33);

      await pumpTall(tester, const ReadingHistoryScreen());

      expect(find.text('Book b1'), findsNWidgets(2));
      expect(find.text('Book b2'), findsOneWidget);
      expect(find.text('Pages 207 → 240'), findsOneWidget);
      expect(find.text('33 pages · 33 min'), findsOneWidget);
      expect(find.text('Pages 182 → 207'), findsOneWidget);
      expect(find.text('25 pages · 41 min'), findsOneWidget);
      expect(find.text('Pages 5 → 30'), findsOneWidget);
      expect(find.text('25 pages · 20 min'), findsOneWidget);

      // Newest first in the rendered order.
      final ranges = tester
          .widgetList<Text>(find.textContaining('Pages '))
          .map((t) => t.data)
          .toList();
      expect(ranges, ['Pages 207 → 240', 'Pages 5 → 30', 'Pages 182 → 207']);
    });

    testWidgets('still renders a session whose book has been removed', (
      tester,
    ) async {
      await build([_entry('b1', currentPage: 100)]);
      await recordSession('b1', 140, 25);
      await state.removeBook('b1');

      await pumpTall(tester, const ReadingHistoryScreen());

      expect(find.text('Pages 100 → 140'), findsOneWidget);
      expect(find.text('40 pages · 25 min'), findsOneWidget);
    });

    testWidgets('renders a zero-page session honestly', (tester) async {
      await build([_entry('b1', currentPage: 207)]);
      await recordSession('b1', 207, 12);

      await pumpTall(tester, const ReadingHistoryScreen());

      expect(find.text('Pages 207 → 207'), findsOneWidget);
      expect(find.text('0 pages · 12 min'), findsOneWidget);
    });
  });

  group('SessionHistoryList', () {
    testWidgets('renders nothing for an empty list', (tester) async {
      await build([_entry('b1')]);
      await pumpTall(
        tester,
        Scaffold(body: SessionHistoryList(sessions: const [])),
      );
      expect(find.textContaining('Pages'), findsNothing);
    });

    testWidgets('groups entries under a day heading', (tester) async {
      await build([_entry('b1', currentPage: 1)]);
      await recordSession('b1', 26, 25);
      final session = (await sessions.recentSessions()).single;

      await pumpTall(
        tester,
        Scaffold(body: SessionHistoryList(sessions: [session])),
      );

      expect(find.textContaining('Pages'), findsOneWidget);
      // The heading is the session's own local calendar day.
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final local = session.startedAt.toLocal();
      expect(
        find.text('${months[local.month - 1].toUpperCase()} ${local.day}'),
        findsOneWidget,
      );
    });

    testWidgets('tapping a row edits it', (tester) async {
      await build([_entry('b1', currentPage: 1)]);
      await recordSession('b1', 26, 25);
      final session = (await sessions.recentSessions()).single;
      final edited = <String>[];

      await pumpTall(
        tester,
        Scaffold(
          body: SessionHistoryList(
            sessions: [session],
            onEdit: (s) => edited.add(s.id),
          ),
        ),
      );
      await tester.tap(find.textContaining('Pages'));
      await tester.pumpAndSettle();
      expect(edited, [session.id]);
    });

    testWidgets('swiping left asks to delete and leaves the row to the '
        'caller', (tester) async {
      await build([_entry('b1', currentPage: 1)]);
      await recordSession('b1', 26, 25);
      final session = (await sessions.recentSessions()).single;
      final asked = <String>[];

      await pumpTall(
        tester,
        Scaffold(
          body: SessionHistoryList(
            sessions: [session],
            onDelete: (s) async => asked.add(s.id),
          ),
        ),
      );
      await tester.drag(find.textContaining('Pages'), const Offset(-600, 0));
      await tester.pumpAndSettle();

      expect(asked, [session.id]);
      // The caller confirms and reloads; the row never removes itself, so a
      // declined delete leaves it in place.
      expect(find.textContaining('Pages'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
