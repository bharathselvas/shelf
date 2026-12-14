import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_goal.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';

import '../helpers/mock/mock_book_repository.dart';
import '../helpers/mock/mock_library_repositories.dart';
import '../helpers/mock/mock_profile_repository.dart';
import '../helpers/mock/mock_reading_session_repository.dart';
import '../helpers/mock/mock_shelf_repository.dart';

/// Loads the real fonts so golden images show the app as a reader sees it,
/// rather than flutter_test's placeholder boxes.
Future<void> loadShelfFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final file = File(path);
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await load('Inter', [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
    'assets/fonts/Inter-Bold.ttf',
  ]);
  final home = Platform.environment['HOME'] ?? '';
  final pubCache = Platform.environment['PUB_CACHE'] ?? '$home/.pub-cache';
  final cupertino = Directory('$pubCache/hosted/pub.dev')
      .listSync()
      .whereType<Directory>()
      .where((d) => d.path.contains('cupertino_icons-'))
      .map((d) => '${d.path}/assets/CupertinoIcons.ttf')
      .toList();
  await load('packages/cupertino_icons/CupertinoIcons', cupertino);
  // The editorial serif. Not bundled by the app (it uses the platform serif),
  // so use one if this machine has it.
  await load('serif', [
    '/usr/share/fonts/google-noto-vf/NotoSerif[wght].ttf',
    '/usr/share/fonts/truetype/noto/NotoSerif-Regular.ttf',
  ]);
}

Book _book(
  String id,
  String title,
  String author, {
  int? pages,
  List<String> genres = const ['Fiction'],
}) => Book(
  id: id,
  title: title,
  author: author,
  coverUrl: '',
  genres: genres,
  totalPages: pages,
  synopsis:
      'A quiet, closely observed novel about attention, memory and the '
      'small rituals that hold a life together.',
);

/// A realistic library for screenshots: books in every status, a week of
/// sessions, quotes, notes and a rating. Dates are fixed so images are stable.
Future<ShelfState> goldenLibrary() async {
  final now = DateTime(2026, 10, 8, 21);
  final sessions = MockReadingSessionRepository();
  final state = ShelfState(
    shelfRepository: MockShelfRepository(
      seed: [
        ShelfBook(
          book: _book(
            'b1',
            'The Remains of the Day',
            'Kazuo Ishiguro',
            pages: 258,
          ),
          status: ReadingStatus.reading,
          currentPage: 164,
        ),
        ShelfBook(
          book: _book(
            'b2',
            'Atomic Habits',
            'James Clear',
            pages: 320,
            genres: const ['Non-fiction'],
          ),
          status: ReadingStatus.reading,
          currentPage: 42,
        ),
        ShelfBook(
          book: _book('b3', 'Piranesi', 'Susanna Clarke', pages: 272),
          status: ReadingStatus.finished,
          currentPage: 272,
        ),
        ShelfBook(
          book: _book(
            'b4',
            'Project Hail Mary',
            'Andy Weir',
            pages: 496,
            genres: const ['Science fiction'],
          ),
          status: ReadingStatus.finished,
          currentPage: 496,
        ),
        ShelfBook(
          book: _book('b5', 'Middlemarch', 'George Eliot', pages: 880),
          status: ReadingStatus.wantToRead,
        ),
        ShelfBook(
          book: _book('b6', 'The Overstory', 'Richard Powers', pages: 502),
          status: ReadingStatus.wantToRead,
        ),
      ],
    ),
    bookRepository: MockBookRepository(),
    profile: MockProfileRepository.profile,
    profileRepository: MockProfileRepository(),
    sessionRepository: sessions,
    goalRepository: MockReadingGoalRepository(),
    noteRepository: MockBookNoteRepository(),
    bookmarkRepository: MockBookmarkRepository(),
    quoteRepository: MockBookQuoteRepository(),
    reviewRepository: MockBookReviewRepository(),
    nowFn: () => now.toUtc(),
  );
  await state.init();
  var page = 100;
  for (var day = 6; day >= 0; day--) {
    final start = DateTime(2026, 10, 8 - day, 20);
    final pages = 8 + (day * 7) % 19;
    await sessions.addSession(
      ReadingSession(
        id: 's$day',
        bookId: 'b1',
        startedAt: start.toUtc(),
        endedAt: start.add(Duration(minutes: 18 + day * 4)).toUtc(),
        startPage: page,
        endPage: page + pages,
      ),
    );
    page += pages;
  }
  await state.addQuote(
    bookId: 'b1',
    text:
        'What is the point of worrying oneself too much about what one '
        'could or could not have done to control the course one\'s life took?',
    page: 243,
  );
  await state.addQuote(
    bookId: 'b3',
    text: 'The Beauty of the House is immeasurable; its Kindness infinite.',
    page: 5,
  );
  await state.addNote(
    bookId: 'b1',
    text: 'Stevens never says what he feels; the landscape says it for him.',
    page: 98,
  );
  await state.setReview(bookId: 'b3', rating: 5, review: 'Luminous.');
  await state.saveGoal(
    type: ReadingGoalType.booksPerYear,
    target: 24,
    year: 2026,
  );
  return state;
}
