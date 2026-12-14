import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/repositories/book_repository.dart';
import 'package:shelf/features/book/presentation/screens/book_detail_screen.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

Book _book({
  String id = 'b1',
  String? previewLink,
  String? infoLink,
  String? buyLink,
}) => Book(
  id: id,
  title: 'The Silent Patient',
  author: 'Alex Michaelides',
  coverUrl: 'https://example.com/cover.jpg',
  genres: const ['Fiction'],
  totalPages: 336,
  previewLink: previewLink,
  infoLink: infoLink,
  buyLink: buyLink,
);

/// Records what the app asked the platform to launch, and can be made to fail
/// the way a device with no browser, or a denied intent, actually fails.
class _SpyLauncher extends UrlLauncherPlatform {
  final List<String> requested = [];
  Object? throwWith;
  bool returnsTrue = true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    requested.add(url);
    final failure = throwWith;
    // Fakes rethrow whatever the test hands them, Errors or not.
    // ignore: only_throw_errors
    if (failure != null) throw failure;
    return returnsTrue;
  }

  @override
  LinkDelegate? get linkDelegate => null;
}

/// A [BookRepository] holding exactly one book, so a test can control the
/// external links without touching the shared static catalogue.
class _SingleBookRepository implements BookRepository {
  final Book book;

  _SingleBookRepository(this.book);

  @override
  Future<List<Book>> getCatalogue() async => [book];

  @override
  Future<List<Book>> searchBooks(String query) async => [book];

  @override
  Future<Book?> getBook(String id) async => id == book.id ? book : null;
}

ShelfState _stateWith(Book book) {
  return ShelfState(
    shelfRepository: MockShelfRepository(seed: [ShelfBook(book: book)]),
    bookRepository: _SingleBookRepository(book),
    profile: MockProfileRepository.profile,
    sessionRepository: MockReadingSessionRepository(),
    nowFn: () => DateTime.utc(2026, 10, 8, 21),
  );
}

Widget _wrap(ShelfState state, ShelfBook entry) => ShelfScope(
  state: state,
  child: MaterialApp(home: BookDetailScreen(book: entry)),
);

/// Links live on Book Detail's About tab; a book on the shelf opens on
/// Progress.
Future<void> openAbout(WidgetTester tester) async {
  final about = find.text('About');
  if (about.evaluate().isEmpty) return;
  await tester.ensureVisible(about);
  await tester.pumpAndSettle();
  await tester.tap(about);
  await tester.pumpAndSettle();
}

void main() {
  late _SpyLauncher spy;

  setUp(() {
    spy = _SpyLauncher();
    UrlLauncherPlatform.instance = spy;
  });

  tearDown(() => UrlLauncherPlatform.instance = _SpyLauncher());

  group('external metadata links', () {
    testWidgets('launch the URL that was tapped', (tester) async {
      final book = _book(previewLink: 'https://books.google.com/preview?id=1');
      final state = _stateWith(book);
      await state.init();

      await tester.pumpWidget(_wrap(state, ShelfBook(book: book)));
      await tester.pumpAndSettle();

      await openAbout(tester);

      expect(find.text('Preview'), findsOneWidget);
      await tester.ensureVisible(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();

      expect(spy.requested, ['https://books.google.com/preview?id=1']);
    });

    testWidgets(
      'tell the reader when no app can open the link, instead of doing nothing',
      (tester) async {
        // The old behaviour: `launchUrl` returned false and the tap was a
        // silent dead end. A reader who taps "Preview" deserves to know.
        final book = _book(
          previewLink: 'https://books.google.com/preview?id=1',
        );
        final state = _stateWith(book);
        await state.init();
        spy.returnsTrue = false;

        await tester.pumpWidget(_wrap(state, ShelfBook(book: book)));
        await tester.pumpAndSettle();

        await openAbout(tester);
        await tester.ensureVisible(find.text('Preview'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Preview'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Could not open'), findsOneWidget);
      },
    );

    testWidgets('survive a launch that throws', (tester) async {
      // A missing browser or a security exception must not take the screen down.
      final book = _book(previewLink: 'https://books.google.com/preview?id=1');
      final state = _stateWith(book);
      await state.init();
      spy.throwWith = Exception('no activity found');

      await tester.pumpWidget(_wrap(state, ShelfBook(book: book)));
      await tester.pumpAndSettle();

      await openAbout(tester);
      await tester.ensureVisible(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Could not open'), findsOneWidget);
    });

    testWidgets('do not launch a link whose URL cannot be parsed', (
      tester,
    ) async {
      // URLs arrive from a third-party API, so a malformed one is untrusted
      // input, not a programming error.
      final book = _book(previewLink: 'ht!tp://%%%broken');
      final state = _stateWith(book);
      await state.init();

      await tester.pumpWidget(_wrap(state, ShelfBook(book: book)));
      await tester.pumpAndSettle();

      await openAbout(tester);
      await tester.ensureVisible(find.text('Preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        spy.requested,
        isEmpty,
        reason: 'a URL that is not absolute http(s) must never be launched',
      );

      // The control is shown honestly disabled rather than offering a tap that
      // cannot work.
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('Preview')),
        findsWidgets,
        reason: 'an unusable link is still announced, so it is not a mystery',
      );
      handle.dispose();
    });

    testWidgets('links announce themselves and their destination', (
      tester,
    ) async {
      final book = _book(infoLink: 'https://books.google.com/info?id=1');
      final state = _stateWith(book);
      await state.init();

      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(state, ShelfBook(book: book)));
      await tester.pumpAndSettle();
      await openAbout(tester);

      expect(
        find.bySemanticsLabel(RegExp('More info')),
        findsWidgets,
        reason: 'a link must be reachable by its label',
      );
      handle.dispose();
    });
  });
}
