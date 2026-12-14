import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/features/shelf/presentation/widgets/manual_book_sheet.dart';

import 'test_state.dart';

void main() {
  testWidgets('adds a private book without catalogue search', (tester) async {
    final state = testMocks();
    await tester.pumpWidget(
      MaterialApp(
        home: ShelfScope(
          state: state,
          child: const Scaffold(body: ManualBookSheet()),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).at(0), 'The Dispossessed');
    await tester.enterText(find.byType(TextField).at(1), 'Ursula K. Le Guin');
    await tester.enterText(find.byType(TextField).at(2), '341');
    await tester.tap(find.text('Add to shelf'));
    await tester.pumpAndSettle();

    expect(state.bookCount, 1);
    expect(state.allBooks.single.title, 'The Dispossessed');
    expect(state.allBooks.single.author, 'Ursula K. Le Guin');
    expect(state.allBooks.single.totalPages, 341);
    expect(state.allBooks.single.book.source, 'Manual');
  });
}
