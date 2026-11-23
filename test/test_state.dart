import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/repositories/book_repository.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

/// Test-only composition of application state on the in-memory backend.
///
/// Production code must build [ShelfState] explicitly in `main.dart`; this
/// shortcut exists so tests (and only tests) can skip that ceremony.
///
/// The mock backend is wired with **every** repository the local backend has —
/// sessions, goals and the per-book content — so a screen behaves here the way
/// it does on a device. Tests that need a feature to be absent can build a
/// [ShelfState] by hand without it.
ShelfState testMocks({
  int readingGoal = 12,
  MockReadingSessionRepository? sessions,
  MockShelfRepository? shelf,
  MockProfileRepository? profileRepository,
  MockBookQuoteRepository? quoteRepository,
  BookRepository? bookRepository,
}) => ShelfState(
  shelfRepository: shelf ?? MockShelfRepository(),
  bookRepository: bookRepository ?? MockBookRepository(),
  profile: MockProfileRepository.profile,
  readingGoal: readingGoal,
  profileRepository: profileRepository,
  sessionRepository: sessions ?? MockReadingSessionRepository(),
  goalRepository: MockReadingGoalRepository(),
  noteRepository: MockBookNoteRepository(),
  bookmarkRepository: MockBookmarkRepository(),
  quoteRepository: quoteRepository ?? MockBookQuoteRepository(),
  reviewRepository: MockBookReviewRepository(),
);
