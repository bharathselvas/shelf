import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/home_widget_sync.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'test_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final book = ShelfBook(
    book: Book(
      id: 'b1',
      title: 'The Remains of the Day',
      author: 'Kazuo Ishiguro',
      coverUrl: '',
      genres: const [],
      totalPages: 200,
    ),
    status: ReadingStatus.reading,
    currentPage: 50,
  );

  test('the widget snapshot carries the book, today and the streak', () async {
    final now = DateTime(2026, 10, 8, 21);
    final state = ShelfState(
      shelfRepository: MockShelfRepository(seed: [book]),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: MockReadingSessionRepository(),
      nowFn: () => now,
    );
    await state.init();
    await state.addSession(
      bookId: 'b1',
      startTime: DateTime(2026, 10, 8, 20),
      endTime: DateTime(2026, 10, 8, 20, 25),
      startPage: 50,
      endPage: 60,
    );

    final sent = <MethodCall>[];
    const channel = MethodChannel('test/widget');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          sent.add(call);
          return null;
        });

    final data = await HomeWidgetSync(state, channel: channel).push();
    expect(data!['title'], 'The Remains of the Day');
    expect(data['minutesToday'], 25);
    expect(data['goal'], 20);
    expect(data['streak'], 1);
    expect(sent.single.method, 'update');
    expect(data['quotes'], '[]', reason: 'no quotes saved yet');
  });

  test('without the widget channel it is a quiet no-op', () async {
    final state = ShelfState(
      shelfRepository: MockShelfRepository(),
      bookRepository: MockBookRepository(),
      profile: MockProfileRepository.profile,
      sessionRepository: MockReadingSessionRepository(),
    );
    await state.init();
    final data = await HomeWidgetSync(
      state,
      channel: const MethodChannel('test/absent'),
    ).push();
    expect(data!.containsKey('title'), isFalse);
  });

  test(
    'the quote widget gets book and personal quotes, newest first',
    () async {
      final state = testMocks(
        shelf: MockShelfRepository(seed: [book]),
        quoteRepository: MockBookQuoteRepository(
          seed: [
            Quote(
              id: 'q1',
              bookId: 'b1',
              text: 'A line worth keeping.',
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          ],
          personalSeed: [
            PersonalQuote(
              id: 'p1',
              text: 'My own line.',
              createdAt: DateTime.utc(2026, 2, 1),
            ),
          ],
        ),
      );
      await state.init();
      await state.setPersonalQuoteAuthorFor('p1', 'Rumi');

      final data = await HomeWidgetSync(
        state,
        channel: const MethodChannel('test/absent'),
      ).push();
      final quotes = (jsonDecode(data!['quotes']! as String) as List)
          .cast<Map<String, dynamic>>();
      expect(quotes.map((q) => q['text']), [
        'My own line.',
        'A line worth keeping.',
      ]);
      expect(quotes.first['source'], 'Rumi');
      expect(quotes.last['source'], 'The Remains of the Day · Kazuo Ishiguro');
    },
  );
}
