import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_settings_repository.dart';
import 'package:shelf/data/transfer/shelf_transfer_service.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/settings/presentation/screens/settings_screen.dart';
import 'package:shelf/features/profile/presentation/widgets/reading_heatmap.dart';
import 'package:shelf/features/quotes/presentation/screens/quotes_screen.dart';

import 'fixtures/static_catalogue.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'helpers/sqlite3_test_bootstrap.dart';
import 'test_state.dart';

Widget _wrap(ShelfState state, Widget child) => ShelfScope(
  state: state,
  child: MaterialApp(theme: AppTheme.light, home: child),
);

void main() {
  setUpAll(ensureSqliteForTests);

  test('the daily goal is stored and survives an import', () async {
    final db = openInMemoryShelfDatabase();
    addTearDown(db.dispose);
    final settings = LocalSettingsRepository(db);
    expect((await settings.getSettings()).dailyGoalMinutes, 20);
    await settings.setDailyGoalMinutes(45);
    final transfer = ShelfTransferService(db);
    await transfer.applyImport(
      transfer.parseImport(await transfer.exportJson()),
    );
    expect((await settings.getSettings()).dailyGoalMinutes, 45);
  });

  test('a personal quote keeps the author typed with it', () async {
    final state = testMocks();
    await state.init();
    expect(
      await state.addPersonalQuote(text: 'Slow down.', author: '  Mira  '),
      isTrue,
    );
    final quote = (await state.allPersonalQuotes()).single;
    expect(state.authorForPersonalQuote(quote.id), 'Mira');
  });

  testWidgets('the daily goal is edited in Settings', (tester) async {
    final state = testMocks();
    await state.init();
    await tester.pumpWidget(_wrap(state, const SettingsScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Daily reading goal'));
    await tester.tap(find.text('Daily reading goal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 minutes'));
    await tester.pumpAndSettle();

    expect(state.dailyGoalMinutes, 30);
    expect(find.text('30 minutes a day'), findsOneWidget);
  });

  testWidgets('Personal is always listed, and sorts from inside', (
    tester,
  ) async {
    final state = testMocks();
    await state.init();
    await state.addPersonalQuote(text: 'Banana line');
    await state.addPersonalQuote(text: 'apple line', author: 'Mira');
    await tester.pumpWidget(_wrap(state, const QuotesScreen()));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Sort quotes'), findsNothing);
    expect(find.text('Shuffle'), findsOneWidget);
    await tester.tap(find.text('Personal').first);
    await tester.pumpAndSettle();
    expect(find.text('Shuffle'), findsNothing);

    bool appleFirst() =>
        tester.getTopLeft(find.textContaining('apple line')).dy <
        tester.getTopLeft(find.textContaining('Banana line')).dy;
    Future<void> sortBy(String label) async {
      await tester.tap(find.byTooltip('Sort quotes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    expect(find.text('Mira'), findsOneWidget);
    expect(appleFirst(), isTrue);
    await sortBy('A–Z ↑');
    expect(appleFirst(), isFalse);
    await sortBy('Date added');
    await tester.tap(find.byTooltip('Sort quotes'));
    await tester.pumpAndSettle();
    expect(find.text('Date added ↑'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back to books'));
    await tester.pumpAndSettle();
    expect(find.text('Shuffle'), findsOneWidget);
  });

  testWidgets('an empty Personal stays first and opens', (tester) async {
    final state = testMocks(
      shelf: MockShelfRepository(
        seed: [ShelfBook(book: MockCatalogue.silentWoods)],
      ),
    );
    await state.init();
    await state.addQuote(bookId: 'book-003', text: 'From a book.');
    await tester.pumpWidget(_wrap(state, const QuotesScreen()));
    await tester.pumpAndSettle();

    expect(find.text('0 quotes'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Your own lines')).dx,
      lessThan(tester.getTopLeft(find.text('1 quote')).dx),
    );
    await tester.tap(find.text('Personal').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Sort quotes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('year selector is always there; day labels stay put', (
    tester,
  ) async {
    final state = testMocks();
    await tester.pumpWidget(
      _wrap(
        state,
        Scaffold(
          body: SingleChildScrollView(
            child: ReadingHeatmap(
              sessions: const [],
              library: const [],
              now: DateTime(2026, 12, 14),
              goalMinutes: 20,
              firstYear: 2025,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final label = find.text('M');
    final before = tester.getTopLeft(label).dx;
    await tester.drag(
      find.byKey(const ValueKey('reading-heatmap-canvas')),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(label).dx, before);

    await tester.tap(find.byKey(const ValueKey('heatmap-year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('0 active days in 2025'), findsOneWidget);
  });
}
