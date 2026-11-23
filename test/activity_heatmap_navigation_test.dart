import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/features/analytics/presentation/screens/analytics_screen.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

void main() {
  testWidgets('Analytics links activity to the Profile heatmap', (
    tester,
  ) async {
    final sessions = MockReadingSessionRepository();
    final state = ShelfState(
      shelfRepository: MockShelfRepository(
        seed: [
          ShelfBook(
            book: Book(
              id: 'b1',
              title: 'Book b1',
              author: 'Author b1',
              coverUrl: '',
              genres: const ['Fiction'],
              totalPages: 320,
            ),
          ),
        ],
      ),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: sessions,
      nowFn: () => DateTime.utc(2026, 10, 8, 21),
    );
    await state.init();
    await sessions.addSession(
      ReadingSession(
        id: 's1',
        bookId: 'b1',
        startedAt: DateTime.utc(2026, 10, 8, 8),
        endedAt: DateTime.utc(2026, 10, 8, 9),
        startPage: 0,
        endPage: 30,
      ),
    );

    await tester.pumpWidget(
      ShelfScope(
        state: state,
        child: const MaterialApp(home: Scaffold(body: AnalyticsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('View heatmap'), findsOneWidget);
  });
}
