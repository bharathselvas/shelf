import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/book/presentation/widgets/book_cover_widget.dart';
import 'package:shelf/features/quotes/presentation/screens/quotes_screen.dart';
import 'package:shelf/features/quotes/presentation/share/quote_card_renderer.dart';
import 'package:shelf/core/theme/shelf_colors.dart';

import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

import 'package:shelf/core/theme/app_icons.dart';

void main() {
  final book = ShelfBook(
    book: Book(
      id: 'book-1',
      title: 'A Very Good Book',
      author: 'An Exact Author',
      coverUrl: '',
      genres: const [],
    ),
  );

  Future<ShelfState> stateWithQuotes({
    List<PersonalQuote> personalQuotes = const [],
  }) async {
    final state = testMocks(
      shelf: MockShelfRepository(seed: [book]),
      quoteRepository: MockBookQuoteRepository(
        seed: [
          Quote(
            id: 'quote-1',
            bookId: book.id,
            text: 'A line worth keeping.',
            page: 42,
            createdAt: DateTime.utc(2026, 1, 2),
          ),
        ],
        personalSeed: personalQuotes,
      ),
    );
    await state.init();
    return state;
  }

  /// "By book" is the default arrangement; most tests read the flat list.
  Future<void> showShuffle(WidgetTester tester) async {
    await tester.tap(find.text('Shuffle'));
    await tester.pumpAndSettle();
  }

  Widget wrap(ShelfState state) => ShelfScope(
    state: state,
    child: const MaterialApp(home: QuotesScreen()),
  );

  testWidgets('shows a saved quote with its book attribution', (tester) async {
    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    expect(
      tester.widget<Text>(find.text('Collected lines')).style?.fontSize,
      24,
    );
    expect(find.text('A Very Good Book'), findsAtLeastNWidgets(1));
    expect(find.text('An Exact Author'), findsAtLeastNWidgets(1));
    expect(find.text('p. 42'), findsOneWidget);
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);
    final labels = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((widget) => widget.properties.label);
    expect(labels, contains('Quote from A Very Good Book by An Exact Author'));
  });

  testWidgets('book quotes can be edited from Collected lines', (tester) async {
    final state = await stateWithQuotes();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.byTooltip('Saved quote actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit quote'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'An edited line.');
    await tester.enterText(fields.at(1), '51');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.textContaining('An edited line.'), findsOneWidget);
    final saved = await state.bookContent(book.id);
    expect(saved.quotes.single.text, 'An edited line.');
    expect(saved.quotes.single.page, 51);
  });

  testWidgets('personal quotes can be edited from Collected lines', (
    tester,
  ) async {
    final personal = PersonalQuote(
      id: 'personal-1',
      text: 'My original line.',
      isFavorite: true,
      createdAt: DateTime.utc(2026, 1, 2),
    );
    final state = await stateWithQuotes(personalQuotes: [personal]);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.byTooltip('Personal quote actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit quote'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField),
      'My edited personal line.',
    );
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final updated = await state.quoteRepository!.getPersonalQuote(personal.id);
    expect(find.textContaining('My edited personal line.'), findsOneWidget);
    expect(updated!.text, 'My edited personal line.');
    expect(updated.isFavorite, isTrue);
  });

  testWidgets('book quotes can be deleted from Collected lines', (
    tester,
  ) async {
    final state = await stateWithQuotes();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.byTooltip('Saved quote actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete quote'));
    await tester.pumpAndSettle();
    expect(find.text('Delete saved quote?'), findsOneWidget);

    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsNothing);
    expect((await state.bookContent(book.id)).quotes, isEmpty);
  });

  testWidgets('personal quotes can be deleted from Collected lines', (
    tester,
  ) async {
    final personal = PersonalQuote(
      id: 'personal-1',
      text: 'My personal line.',
      createdAt: DateTime.utc(2026, 1, 2),
    );
    final state = await stateWithQuotes(personalQuotes: [personal]);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.byTooltip('Personal quote actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete quote'));
    await tester.pumpAndSettle();
    expect(find.text('Delete personal quote?'), findsOneWidget);

    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('My personal line.'), findsNothing);
    expect(await state.quoteRepository!.allPersonalQuotes(), isEmpty);
  });

  testWidgets('invalid cover dimensions use a finite portrait ratio', (
    tester,
  ) async {
    for (final (width, height) in [
      (84.0, 0.0),
      (84.0, double.infinity),
      (double.nan, 126.0),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 84,
            height: 126,
            child: BookCoverWidget(
              book: book.book,
              width: width,
              height: height,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final aspectRatio = tester.widget<AspectRatio>(
        find.descendant(
          of: find.byType(BookCoverWidget),
          matching: find.byType(AspectRatio),
        ),
      );
      expect(aspectRatio.aspectRatio, 2 / 3);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('opens the quote share sheet with the card only', (tester) async {
    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.textContaining('A line worth keeping.').first);
    await tester.pumpAndSettle();

    expect(find.text('Share quote'), findsOneWidget);
    final preview = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == 'Share image preview',
    );
    expect(preview, findsOneWidget);
    expect(find.text('Story'), findsNothing, reason: 'the card alone');
    expect(find.text('Show Shelf mark'), findsOneWidget);
    expect(find.text('Author'), findsNothing, reason: 'a book quote');
    expect(find.text('Share image'), findsOneWidget);
    expect(find.byTooltip('Save to gallery'), findsOneWidget);
    expect(find.byTooltip('Copy quote text'), findsOneWidget);
    final card = tester.getSize(preview);
    expect(card.height / card.width, lessThan(1.2));

    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each personal quote keeps its own author', (tester) async {
    final state = await stateWithQuotes(
      personalQuotes: [
        PersonalQuote(
          id: 'p-1',
          text: 'My own line.',
          createdAt: DateTime.utc(2026, 1, 3),
        ),
        PersonalQuote(
          id: 'p-2',
          text: 'Another line.',
          createdAt: DateTime.utc(2026, 1, 4),
        ),
      ],
    );
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);
    await tester.tap(find.textContaining('My own line.').first);
    await tester.pumpAndSettle();

    expect(find.text('Add a name for this quote'), findsOneWidget);
    await tester.ensureVisible(find.text('Author'));
    await tester.tap(find.text('Author'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '  Rumi  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(state.authorForPersonalQuote('p-1'), 'Rumi');
    expect(state.authorForPersonalQuote('p-2'), '', reason: 'only this one');
    expect(state.personalQuoteAuthor, '');
    expect(find.text('Rumi'), findsWidgets);

    // "Also make this my default name" signs the others too.
    await tester.tap(find.text('Author'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Also make this my default name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(state.personalQuoteAuthor, 'Rumi');
    expect(state.authorForPersonalQuote('p-2'), 'Rumi');
  });

  test('deleting a personal quote forgets its author', () async {
    final state = await stateWithQuotes(
      personalQuotes: [
        PersonalQuote(
          id: 'p-1',
          text: 'My own line.',
          createdAt: DateTime.utc(2026, 1, 3),
        ),
      ],
    );
    await state.setPersonalQuoteAuthorFor('p-1', 'Rumi');
    expect(state.hasOwnPersonalQuoteAuthor('p-1'), isTrue);
    expect(await state.deletePersonalQuote('p-1'), isTrue);
    expect(state.hasOwnPersonalQuoteAuthor('p-1'), isFalse);
  });

  testWidgets('cards are drawn 1080 wide, personal ones without a sleeve', (
    tester,
  ) async {
    final state = await stateWithQuotes();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(QuotesScreen));
    final colors = context.c;
    const content = QuoteCardContent(
      text: 'A line worth keeping.',
      seed: 'book-1',
      title: 'A Very Good Book',
      author: 'An Exact Author',
      page: 42,
    );
    await tester.runAsync(() async {
      final story = await QuoteCardRenderer.render(
        content,
        layout: QuoteCardLayout.story,
        showMark: true,
        colors: colors,
      );
      expect(story.width, 1080);
      expect(story.height, 1920);
      final card = await QuoteCardRenderer.render(
        content,
        layout: QuoteCardLayout.card,
        showMark: false,
        colors: colors,
      );
      expect(card.width, 1080);
      expect(
        card.height,
        lessThan(1920),
        reason: 'a short quote, a short card',
      );
      story.dispose();
      card.dispose();
    });
  });

  test('the size ladder takes the largest size that fits', () {
    // A paragraph whose height is ten times its type size.
    double heightAt(double size) => size * 10;
    expect(
      QuoteCardRenderer.fittestSize(
        QuoteCardRenderer.cardLadder,
        heightAt,
        1000,
      ),
      96,
    );
    expect(
      QuoteCardRenderer.fittestSize(
        QuoteCardRenderer.cardLadder,
        heightAt,
        600,
      ),
      56,
    );
    expect(
      QuoteCardRenderer.fittestSize(QuoteCardRenderer.cardLadder, heightAt, 10),
      32,
      reason: 'the bottom rung is a floor: the card grows instead',
    );
  });

  testWidgets('long quote preview expands without shrinking or overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(354, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final longQuote = List.filled(
      30,
      'A thoughtful sentence that deserves to remain readable',
    ).join(' ');
    final state = testMocks(
      shelf: MockShelfRepository(seed: [book]),
      quoteRepository: MockBookQuoteRepository(
        seed: [
          Quote(
            id: 'long-quote',
            bookId: book.id,
            text: longQuote,
            page: 42,
            createdAt: DateTime.utc(2026, 1, 2),
          ),
        ],
      ),
    );
    await state.init();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    final quote = find.textContaining('A thoughtful sentence').first;
    final quoteRect = tester.getRect(quote);
    await tester.tapAt(Offset(quoteRect.center.dx, quoteRect.top + 12));
    await tester.pumpAndSettle();
    expect(find.text('Share quote'), findsOneWidget);

    final preview = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == 'Share image preview',
    );
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final size = tester.getSize(preview);
    expect(size.height, greaterThan(size.width));
    expect(size.height / size.width, greaterThanOrEqualTo(1.25));
  });

  for (final width in [354.0, 400.0]) {
    for (final textScale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'share studio fits ${width.toInt()}dp at ${textScale}x text',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          final state = await stateWithQuotes();
          await tester.pumpWidget(wrap(state));
          await tester.pumpAndSettle();
          await showShuffle(tester);
          await tester.tap(find.textContaining('A line worth keeping.').first);
          await tester.pumpAndSettle();

          expect(find.text('Share quote'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('explains how to save the first quote', (tester) async {
    final state = testMocks(shelf: MockShelfRepository(seed: [book]));
    await state.init();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    expect(find.text('Save a line worth returning to'), findsOneWidget);
    expect(find.textContaining('write a personal quote'), findsOneWidget);
  });

  testWidgets('creates a personal quote and adds it to favorites', (
    tester,
  ) async {
    final state = testMocks(
      shelf: MockShelfRepository(seed: [book]),
      quoteRepository: MockBookQuoteRepository(),
    );
    await state.init();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.byTooltip('Create a personal quote'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'A thought I want to keep.',
    );
    await tester.tap(find.text('Save to Personal'));
    await tester.pumpAndSettle();

    expect(find.textContaining('A thought I want to keep.'), findsOneWidget);
    await tester.tap(find.byTooltip('Add to favorites').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show favorite quotes'));
    await tester.pumpAndSettle();

    expect(find.textContaining('A thought I want to keep.'), findsOneWidget);
    expect(find.textContaining('A line worth keeping.'), findsNothing);
  });

  testWidgets('by book shows covers and opens that book’s quotes', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.text('By book'));
    await tester.pumpAndSettle();

    expect(find.text('A Very Good Book'), findsAtLeastNWidgets(1));
    expect(find.text('An Exact Author'), findsAtLeastNWidgets(1));
    expect(find.textContaining('A line worth keeping.'), findsNothing);
    final coverSize = tester.getSize(find.byType(BookCoverWidget));
    expect(coverSize.width, greaterThan(100));
    expect(coverSize.height / coverSize.width, closeTo(1.5, 0.01));
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byIcon(AppIcons.checkmark), findsNothing);

    await tester.tap(find.text('A Very Good Book').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);
    expect(find.byTooltip('Back to books'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to books'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsNothing);
  });

  testWidgets('by-book covers fit a narrow screen at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(354, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();

    await showShuffle(tester);
    await tester.tap(find.text('By book'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('A Very Good Book'), findsAtLeastNWidgets(1));
    expect(find.byType(BookCoverWidget), findsOneWidget);
  });

  testWidgets('search filters quotes by text, book title, and author', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await tester.tap(find.byTooltip('Search quotes'));
    await tester.pumpAndSettle();
    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Search quotes, books or authors',
    );
    expect(searchField, findsOneWidget);

    await tester.enterText(searchField, 'A line worth keeping');
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);
    expect(find.text('1 matching line'), findsOneWidget);

    await tester.enterText(searchField, 'A Very Good Book');
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);

    await tester.enterText(searchField, 'An Exact Author');
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);

    await tester.enterText(searchField, 'not in this collection');
    await tester.pumpAndSettle();
    expect(find.text('No quotes match your search.'), findsOneWidget);

    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);
  });

  PersonalQuote personalLine(String id, String text) =>
      PersonalQuote(id: id, text: text, createdAt: DateTime.utc(2026, 1, 3));

  Future<void> searchFor(WidgetTester tester, String query) async {
    if (find.byType(TextField).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Search quotes'));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle();
  }

  testWidgets('search finds personal quotes by their own author', (
    tester,
  ) async {
    final state = await stateWithQuotes(
      personalQuotes: [
        personalLine('p-1', 'A line by the poet.'),
        personalLine('p-2', 'A line by someone else.'),
      ],
    );
    await state.setPersonalQuoteAuthorFor('p-1', 'Jalal Rumi');
    await state.setPersonalQuoteAuthorFor('p-2', 'Mira');
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await showShuffle(tester);

    await searchFor(tester, 'rUMi');
    expect(find.text('1 matching line'), findsOneWidget);
    expect(find.textContaining('A line by the poet.'), findsOneWidget);
    expect(find.textContaining('A line by someone else.'), findsNothing);
  });

  testWidgets('search finds unsigned personal quotes by the default name', (
    tester,
  ) async {
    final state = await stateWithQuotes(
      personalQuotes: [
        personalLine('p-1', 'An unsigned line.'),
        personalLine('p-2', 'A signed line.'),
      ],
    );
    await state.setPersonalQuoteAuthor('Mira');
    await state.setPersonalQuoteAuthorFor('p-2', 'Rumi');
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    await searchFor(tester, 'mira');
    expect(find.textContaining('An unsigned line.'), findsOneWidget);
    expect(find.textContaining('A signed line.'), findsNothing);
  });

  testWidgets('searching by book lists the quotes, then restores covers', (
    tester,
  ) async {
    final state = await stateWithQuotes(
      personalQuotes: [personalLine('p-1', 'My own copy.')],
    );
    await state.setPersonalQuoteAuthorFor('p-1', 'An Exact Author');
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsNothing);

    await searchFor(tester, 'exact author');
    expect(find.text('2 matching lines'), findsOneWidget);
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);
    expect(find.textContaining('My own copy.'), findsOneWidget);
    expect(find.text('A Very Good Book'), findsOneWidget);
    expect(find.text('An Exact Author'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A line worth keeping.'), findsNothing);
    expect(find.text('1 quote'), findsNWidgets(2));
  });

  testWidgets('searching inside a book stays in that book', (tester) async {
    final state = await stateWithQuotes(
      personalQuotes: [personalLine('p-1', 'My own copy.')],
    );
    await state.setPersonalQuoteAuthorFor('p-1', 'An Exact Author');
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A Very Good Book').first);
    await tester.pumpAndSettle();

    await searchFor(tester, 'exact author');
    expect(find.text('1 matching line'), findsOneWidget);
    expect(find.textContaining('A line worth keeping.'), findsOneWidget);
    expect(find.textContaining('My own copy.'), findsNothing);
  });

  testWidgets('a long personal author fits a narrow screen at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(354, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    const author = 'Maria Alexandra Konstantinopoulou-Smiths';
    expect(author.length, ShelfState.personalQuoteAuthorMaxLength);
    final state = await stateWithQuotes(
      personalQuotes: [personalLine('p-1', 'My own line.')],
    );
    await state.setPersonalQuoteAuthorFor('p-1', author);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    await searchFor(tester, 'konstantin');
    expect(find.text(author), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expanded search fits a narrow screen at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(354, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();

    await showShuffle(tester);
    await tester.tap(find.byTooltip('Search quotes'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsOneWidget);
  });
}
