import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/core/theme/app_theme.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/features/shelf/presentation/widgets/manual_book_sheet.dart';

import 'helpers/sqlite3_test_bootstrap.dart';
import 'test_state.dart';

Book _book(String id, {List<String> genres = const []}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author',
  coverUrl: '',
  genres: genres,
);

void main() {
  setUpAll(ensureSqliteForTests);

  test('saved genres persist', () async {
    final db = openInMemoryShelfDatabase();
    addTearDown(db.dispose);
    final shelf = LocalShelfRepository(db);
    await shelf.addBook(_book('a'));
    expect(await shelf.updateGenres('a', ['Poetry', 'History']), isTrue);
    expect((await shelf.getEntry('a'))!.genres, ['Poetry', 'History']);
    expect(await shelf.updateGenres('missing', ['Poetry']), isFalse);
  });

  test('genres are trimmed and listed once', () async {
    final state = testMocks();
    await state.init();
    await state.addBook(_book('a'));
    expect(
      await state.updateGenres('a', [' Poetry ', 'poetry', '', 'History']),
      isTrue,
    );
    expect(state.bookById('a')!.genres, ['Poetry', 'History']);
  });

  testWidgets('a reader picks and creates genres for a new book', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = testMocks();
    await state.init();
    await tester.pumpWidget(
      ShelfScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ManualBookSheet()),
        ),
      ),
    );
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Mine');
    await tester.enterText(find.widgetWithText(TextField, 'Author'), 'Me');
    await tester.tap(find.text('Genre'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fiction'));
    await tester.enterText(
      find.widgetWithText(TextField, 'New genre'),
      'Cosy mystery',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Fiction, Cosy mystery'), findsOneWidget);

    await tester.tap(find.text('Add to shelf'));
    await tester.pumpAndSettle();
    final saved = state.allBooks.firstWhere((b) => b.title == 'Mine');
    expect(saved.genres, ['Fiction', 'Cosy mystery']);
  });
}
