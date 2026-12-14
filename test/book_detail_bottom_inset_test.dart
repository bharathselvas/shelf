import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/book/presentation/screens/book_detail_screen.dart';

import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

void main() {
  testWidgets('Book Detail scrolls its end clear of the tab bar', (
    tester,
  ) async {
    final book = ShelfBook(
      book: Book(
        id: 'b1',
        title: 'A Book',
        author: 'An Author',
        coverUrl: '',
        genres: const [],
        totalPages: 300,
        synopsis: List.filled(80, 'A long synopsis sentence.').join(' '),
      ),
      status: ReadingStatus.reading,
      currentPage: 10,
    );
    final state = testMocks(shelf: MockShelfRepository(seed: [book]));
    await state.init();
    const barHeight = 90.0;
    await tester.pumpWidget(
      ShelfScope(
        state: state,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 800),
              padding: EdgeInsets.only(bottom: barHeight),
            ),
            child: BookDetailScreen(book: book),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();

    final scroll = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView).first,
    );
    expect(
      (scroll.padding! as EdgeInsets).bottom,
      barHeight,
      reason: 'the last section can scroll up past the tab bar',
    );
  });
}
