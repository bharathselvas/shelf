import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/data/mock/mock_book_repository.dart';
import 'package:shelf/data/mock/mock_profile_repository.dart';
import 'package:shelf/data/mock/mock_shelf_repository.dart';

/// Test-only composition of application state on the in-memory backend.
///
/// Production code must build [ShelfState] explicitly in `main.dart`; this
/// shortcut exists so tests (and only tests) can skip that ceremony.
ShelfState testMocks({int readingGoal = 12}) => ShelfState(
  shelfRepository: MockShelfRepository(),
  bookRepository: MockBookRepository(),
  profile: MockProfileRepository.profile,
  readingGoal: readingGoal,
);
