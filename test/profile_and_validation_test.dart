import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/book_content.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_activity.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/models/user_profile.dart';
import 'package:shelf/domain/repositories/profile_repository.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_library_repositories.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_reading_session_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';

Book _named(String id) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: '',
  genres: const ['Fiction'],
  totalPages: 300,
);

ShelfBook _entry(String id, {ReadingStatus status = ReadingStatus.reading}) =>
    ShelfBook(book: _named(id), status: status);

void main() {
  group('profile editing', () {
    test('a backend with no profile writer is not editable', () {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
      );
      expect(state.profileEditable, isFalse);
      expect(state.profile.name, 'Alex Chen');
    });

    test('a rename is persisted and reflected in state', () async {
      final repo = MockProfileRepository();
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        profileRepository: repo,
      );
      expect(state.profileEditable, isTrue);

      expect(await state.saveProfile(name: 'Sam Rivera'), isTrue);
      expect(state.profile.name, 'Sam Rivera');
      expect(
        (await repo.getProfile()).name,
        'Sam Rivera',
        reason: 'it reached the repository, not just the in-memory copy',
      );
      expect(state.lastFailureMessage, isNull);
    });

    test('a blank name is refused with a readable reason', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        profileRepository: MockProfileRepository(),
      );
      expect(await state.saveProfile(name: '   '), isFalse);
      expect(state.lastValidationError, ShelfValidationError.emptyProfileName);
      expect(state.lastFailureMessage, 'Enter a name for your profile.');
      expect(state.profile.name, 'Alex Chen', reason: 'nothing was changed');
    });

    test('an unedited save clears any stale rejection', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        profileRepository: MockProfileRepository(),
      );
      expect(await state.saveProfile(name: '   '), isFalse);
      expect(state.lastValidationError, isNotNull);

      expect(await state.saveProfile(name: 'Alex Chen'), isTrue);
      expect(
        state.lastValidationError,
        isNull,
        reason: 'a no-op save must not leave an old rejection stuck on screen',
      );
    });

    test(
      'a non-http avatar is refused before it can silently fail to load',
      () async {
        final state = ShelfState(
          shelfRepository: MockShelfRepository(),
          bookRepository: MockBookRepository(),
          profile: MockProfileRepository.profile,
          profileRepository: MockProfileRepository(),
        );
        expect(await state.saveProfile(avatarUrl: 'not a url'), isFalse);
        expect(
          state.lastValidationError,
          ShelfValidationError.invalidAvatarUrl,
        );
        expect(
          await state.saveProfile(avatarUrl: 'ftp://example.com/a.png'),
          isFalse,
        );
        expect(
          await state.saveProfile(avatarUrl: 'https://example.com/a.png'),
          isTrue,
        );
        expect(state.profile.avatarUrl, 'https://example.com/a.png');
      },
    );

    test('an empty avatar clears the stored one', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        profileRepository: MockProfileRepository(),
      );
      expect(await state.saveProfile(avatarUrl: ''), isTrue);
      expect(state.profile.avatarUrl, isEmpty);
    });

    test('saving with no repository refuses rather than pretending', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
      );
      expect(await state.saveProfile(name: 'Someone'), isFalse);
      expect(
        state.lastValidationError,
        ShelfValidationError.profileNotEditable,
      );
    });

    test(
      'reloadFromStorage picks up a profile replaced by an import',
      () async {
        final repo = MockProfileRepository();
        final state = ShelfState(
          shelfRepository: MockShelfRepository(),
          bookRepository: MockBookRepository(),
          profile: MockProfileRepository.profile,
          profileRepository: repo,
        );
        await state.init();

        // An import writes a different reader into storage.
        await repo.saveProfile(
          const UserProfile(
            id: 'user-001',
            name: 'Imported Reader',
            avatarUrl: '',
            memberSince: '2020-01-01',
          ),
        );

        expect(state.profile.name, 'Alex Chen', reason: 'not yet reloaded');
        await state.reloadFromStorage();
        expect(state.profile.name, 'Imported Reader');
      },
    );

    test(
      'a failed re-read after a successful write is reported, not swallowed',
      () async {
        final repo = MockProfileRepository();
        await repo.saveProfile(
          const UserProfile(
            id: 'user-001',
            name: 'New Name',
            avatarUrl: '',
            memberSince: '2019',
          ),
        );
        final state = ShelfState(
          shelfRepository: MockShelfRepository(),
          bookRepository: MockBookRepository(),
          profile: MockProfileRepository.profile,
          // Writes succeed; the confirmation read always fails.
          profileRepository: _BrokenReadProfileRepository(repo),
        );

        expect(await state.saveProfile(name: 'New Name'), isFalse);
        expect(
          state.profile.name,
          'New Name',
          reason: 'the write landed, so the header must not keep the old name',
        );
        expect(state.lastError, isNotNull);
      },
    );

    test('a failed write changes nothing and reports the error', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        profileRepository: _FailingProfileRepository(),
      );
      expect(await state.saveProfile(name: 'Nope'), isFalse);
      expect(state.profile.name, 'Alex Chen');
      expect(state.lastError, isNotNull);
    });
  });

  group('rating validation', () {
    late ShelfState state;

    setUp(() async {
      state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: MockReadingSessionRepository(),
        goalRepository: MockReadingGoalRepository(),
        noteRepository: MockBookNoteRepository(),
        bookmarkRepository: MockBookmarkRepository(),
        quoteRepository: MockBookQuoteRepository(),
        reviewRepository: MockBookReviewRepository(),
        nowFn: () => DateTime.utc(2026, 10, 8, 20),
      );
      await state.init();
    });

    test(
      'an out-of-range rating names the rating, not the goal target',
      () async {
        expect(await state.setReview(bookId: 'b1', rating: 0), isFalse);
        expect(state.lastValidationError, ShelfValidationError.invalidRating);
        expect(state.lastFailureMessage, contains('1 and 5'));

        expect(await state.setReview(bookId: 'b1', rating: 6), isFalse);
        expect(state.lastValidationError, ShelfValidationError.invalidRating);
        expect((await state.bookContent('b1')).review, isNull);
      },
    );

    test('a valid rating is stored', () async {
      expect(await state.setReview(bookId: 'b1', rating: 4), isTrue);
      expect((await state.bookContent('b1')).review!.rating, 4);
    });

    test('a rating on a book that is not shelved is refused by name', () async {
      expect(await state.setReview(bookId: 'nope', rating: 3), isFalse);
      expect(state.lastValidationError, ShelfValidationError.unknownBook);
    });

    test('deleting a review that is not there is refused by name', () async {
      expect(await state.deleteReview('b1'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.reviewNotFound);
    });
  });

  group('missing-record deletes explain themselves', () {
    late ShelfState state;

    setUp(() async {
      state = ShelfState(
        shelfRepository: MockShelfRepository(seed: [_entry('b1')]),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: MockReadingSessionRepository(),
        goalRepository: MockReadingGoalRepository(),
        noteRepository: MockBookNoteRepository(),
        bookmarkRepository: MockBookmarkRepository(),
        quoteRepository: MockBookQuoteRepository(),
        reviewRepository: MockBookReviewRepository(),
        nowFn: () => DateTime.utc(2026, 10, 8, 20),
      );
      await state.init();
    });

    test('deleting a note that is not there names the note', () async {
      expect(await state.deleteNote('missing'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.noteNotFound);
    });

    test('deleting a quote that is not there names the quote', () async {
      expect(await state.deleteQuote('missing'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.quoteNotFound);
    });

    test('deleting a bookmark that is not there names the bookmark', () async {
      expect(await state.deleteBookmark('missing'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.bookmarkNotFound);
    });

    test('deleting a goal that is not there names the goal', () async {
      expect(await state.deleteGoal('missing'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.goalNotFound);
    });

    test('updating a note that is not there names the note', () async {
      expect(await state.updateNote(id: 'missing', text: 'hello'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.noteNotFound);
    });

    test('updating a quote that is not there names the quote', () async {
      expect(await state.updateQuote(id: 'missing', text: 'hello'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.quoteNotFound);
    });
  });

  group('shelf refusals are never silent', () {
    late ShelfState state;

    setUp(() async {
      state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        nowFn: () => DateTime.utc(2026, 10, 8, 20),
      );
      await state.init();
    });

    test('adding the same book twice is refused by name', () async {
      expect(await state.addBook(_named('b1')), isTrue);
      expect(state.lastFailureMessage, isNull);

      expect(await state.addBook(_named('b1')), isFalse);
      expect(
        state.lastValidationError,
        ShelfValidationError.alreadyOnShelf,
        reason: 'a silently-refused duplicate reads as a broken button',
      );
      expect(state.lastFailureMessage, 'That book is already on your shelf.');
    });

    test('acting on a book that is not shelved is refused by name', () async {
      for (final call in <Future<bool> Function()>[
        () => state.startReading('ghost'),
        () => state.finish('ghost'),
        () => state.moveToWantToRead('ghost'),
        () => state.updatePage('ghost', 10),
        () => state.removeBook('ghost'),
      ]) {
        expect(await call(), isFalse);
        expect(
          state.lastValidationError,
          ShelfValidationError.unknownBook,
          reason: 'no silent false returns',
        );
      }
    });

    test('an illegal status transition is refused by name', () async {
      await state.addBook(_named('b1'));
      // WANT_TO_READ cannot go straight to FINISHED.
      expect(await state.finish('b1'), isFalse);
      expect(
        state.lastValidationError,
        ShelfValidationError.invalidStatusTransition,
      );

      expect(await state.startReading('b1'), isTrue);
      expect(await state.startReading('b1'), isFalse);
      expect(
        state.lastValidationError,
        ShelfValidationError.invalidStatusTransition,
      );

      expect(await state.finish('b1'), isTrue);
      expect(await state.moveToWantToRead('b1'), isTrue);
      expect(await state.moveToWantToRead('b1'), isFalse);
      expect(
        state.lastValidationError,
        ShelfValidationError.invalidStatusTransition,
      );
    });
  });

  group('starting a session', () {
    late ShelfState state;

    setUp(() async {
      state = ShelfState(
        shelfRepository: MockShelfRepository(
          seed: [
            _entry('b1'),
            _entry('b2', status: ReadingStatus.finished),
          ],
        ),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: MockReadingSessionRepository(),
        goalRepository: MockReadingGoalRepository(),
        noteRepository: MockBookNoteRepository(),
        bookmarkRepository: MockBookmarkRepository(),
        quoteRepository: MockBookQuoteRepository(),
        reviewRepository: MockBookReviewRepository(),
        nowFn: () => DateTime.utc(2026, 10, 8, 20),
      );
      await state.init();
    });

    test('an unknown book is refused with a reason, not silently', () async {
      expect(await state.startReadingSession('nope'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.unknownBook);
    });

    test('a finished book is refused with a reason', () async {
      expect(await state.startReadingSession('b2'), isFalse);
      expect(state.lastValidationError, ShelfValidationError.bookFinished);
      expect(state.lastFailureMessage, 'This book is already finished.');
    });
  });

  group('readingTotals', () {
    test('is null, not zero, when there is no session storage', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
      );
      expect(await state.readingTotals(), isNull);
      expect(state.lastValidationError, ShelfValidationError.unsupported);
    });

    test('is a real zero for a reader who has read nothing', () async {
      final state = ShelfState(
        shelfRepository: MockShelfRepository(),
        bookRepository: MockBookRepository(),
        profile: MockProfileRepository.profile,
        sessionRepository: MockReadingSessionRepository(),
      );
      expect(await state.readingTotals(), SessionTotals.empty);
    });
  });

  group('BookReadingHistory.lastReadAt', () {
    ReadingSession sessionAt(String id, DateTime at) => ReadingSession(
      id: id,
      bookId: 'b1',
      startedAt: at,
      endedAt: at.add(const Duration(minutes: 30)),
      startPage: 0,
      endPage: 10,
    );

    test('is null with no sessions', () {
      expect(
        BookReadingHistory(bookId: 'b1', sessions: const []).lastReadAt,
        isNull,
      );
    });

    test('reports the latest session, newest first', () {
      final older = sessionAt('a', DateTime.utc(2026, 10, 1, 9));
      final newer = sessionAt('b', DateTime.utc(2026, 10, 5, 9));
      expect(
        BookReadingHistory(bookId: 'b1', sessions: [newer, older]).lastReadAt,
        newer.endedAt,
      );
    });

    test('reports the latest session even when the list is ascending', () {
      final older = sessionAt('a', DateTime.utc(2026, 10, 1, 9));
      final newer = sessionAt('b', DateTime.utc(2026, 10, 5, 9));
      expect(
        BookReadingHistory(bookId: 'b1', sessions: [older, newer]).lastReadAt,
        newer.endedAt,
        reason: 'must not depend on the caller having sorted the list',
      );
    });
  });
}

/// A repository whose write succeeds but whose confirmation read always fails.
class _BrokenReadProfileRepository implements ProfileRepository {
  _BrokenReadProfileRepository(this._inner);

  final ProfileRepository _inner;

  @override
  Future<UserProfile> getProfile() async =>
      throw StateError('Bad state: database is locked');

  @override
  Future<void> saveProfile(UserProfile profile) => _inner.saveProfile(profile);
}

/// A repository whose every operation fails.
class _FailingProfileRepository implements ProfileRepository {
  @override
  Future<UserProfile> getProfile() async =>
      throw StateError('Bad state: database is locked');

  @override
  Future<void> saveProfile(UserProfile profile) async =>
      throw StateError('Bad state: database is locked');
}
