import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/book/presentation/widgets/book_cover_widget.dart';
import 'package:shelf/features/quotes/presentation/screens/quotes_screen.dart';

import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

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

  Future<ShelfState> stateWithQuotes() async {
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
      ),
    );
    await state.init();
    return state;
  }

  Widget wrap(ShelfState state) => ShelfScope(
    state: state,
    child: const MaterialApp(home: QuotesScreen()),
  );

  testWidgets('shows a saved quote with its book attribution', (tester) async {
    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();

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

  testWidgets('opens a customizable quote image studio', (tester) async {
    await tester.pumpWidget(wrap(await stateWithQuotes()));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('A line worth keeping.').first);
    await tester.pumpAndSettle();

    final preview = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Share image preview',
      ),
    );
    final previewContainer = preview.child! as Container;
    expect((previewContainer.decoration! as BoxDecoration).border, isNull);
    expect(
      (previewContainer.decoration! as BoxDecoration).borderRadius,
      isNull,
    );
    expect(
      (previewContainer.decoration! as BoxDecoration).gradient,
      isA<LinearGradient>(),
    );
    expect(find.text('Quote image'), findsOneWidget);
    expect(find.text('Paper'), findsOneWidget);
    expect(find.text('Night'), findsOneWidget);
    expect(find.text('Blue-purple'), findsOneWidget);
    expect(find.text('Cover tone'), findsOneWidget);
    expect(find.text('Mild gradient'), findsOneWidget);
    expect(find.text('Moss'), findsOneWidget);
    expect(find.text('Rose'), findsOneWidget);
    expect(find.text('Amber'), findsOneWidget);
    expect(find.text('Slate'), findsOneWidget);
    expect(find.text('FONT STYLE'), findsOneWidget);
    expect(find.text('Classic'), findsOneWidget);
    expect(find.text('Clean'), findsOneWidget);
    expect(find.text('Bold'), findsOneWidget);
    expect(find.text('Share image'), findsOneWidget);
    expect(find.text('A Very Good Book'), findsAtLeastNWidgets(1));
    expect(find.text('An Exact Author'), findsAtLeastNWidgets(1));
    final squarePreview = find.byWidgetPredicate(
      (widget) => widget is AspectRatio && widget.aspectRatio == 1,
    );
    final size = tester.getSize(squarePreview);
    expect(size.width, size.height);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    final solidPreview = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Share image preview',
      ),
    );
    expect(
      (solidPreview.child! as Container).decoration is BoxDecoration,
      isTrue,
    );
    expect(
      ((solidPreview.child! as Container).decoration! as BoxDecoration)
          .gradient,
      isNull,
    );
  });

  testWidgets('long quote export stays square without overflowing', (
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

    final quote = find.textContaining('A thoughtful sentence').first;
    final quoteRect = tester.getRect(quote);
    await tester.tapAt(Offset(quoteRect.center.dx, quoteRect.top + 12));
    await tester.pumpAndSettle();
    expect(find.text('Quote image'), findsOneWidget);

    final squarePreview = find.byWidgetPredicate(
      (widget) => widget is AspectRatio && widget.aspectRatio == 1,
    );
    await tester.ensureVisible(squarePreview);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final size = tester.getSize(squarePreview);
    expect(size.width, size.height);
  });

  testWidgets('explains how to save the first quote', (tester) async {
    final state = testMocks(shelf: MockShelfRepository(seed: [book]));
    await state.init();
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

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

    await tester.tap(find.byTooltip('Create a personal quote'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'A thought I want to keep.');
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

    await tester.tap(find.text('By book'));
    await tester.pumpAndSettle();

    expect(find.text('A Very Good Book'), findsAtLeastNWidgets(1));
    expect(find.text('An Exact Author'), findsAtLeastNWidgets(1));
    expect(find.textContaining('A line worth keeping.'), findsNothing);
    final coverSize = tester.getSize(find.byType(BookCoverWidget));
    expect(coverSize.width, greaterThan(100));
    expect(coverSize.height / coverSize.width, closeTo(1.5, 0.01));
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);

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

    await tester.tap(find.byTooltip('Search quotes'));
    await tester.pumpAndSettle();
    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'Search quotes or books',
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
    await tester.tap(find.byTooltip('Search quotes'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsOneWidget);
  });
}
