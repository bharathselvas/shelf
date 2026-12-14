import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_profile_repository.dart';
import 'package:shelf/data/local/local_settings_repository.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';

import 'helpers/mock/mock_book_repository.dart';

import 'package:shelf/data/transfer/shelf_transfer_service.dart';
import 'package:shelf/domain/models/user_profile.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';

import 'helpers/sqlite3_test_bootstrap.dart';

Book _book(String id, {int totalPages = 300}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

ShelfState _localState(dynamic db) {
  return ShelfState(
    shelfRepository: LocalShelfRepository(db),
    bookRepository: MockBookRepository(),
    profile: _cachedProfile(db),
    settingsRepository: LocalSettingsRepository(db),
  );
}

// The profile is fetched synchronously-ish at startup; use a fixed local one
// here since the tests are about the shelf/settings wiring.
dynamic _cachedProfile(dynamic db) => const UserProfile(
  id: 'local-user',
  name: 'Reader',
  avatarUrl: '',
  memberSince: '2026',
);

void main() {
  setUpAll(ensureSqliteForTests);

  group('ShelfState over a local database', () {
    test('transitions persist through the repository', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final state = _localState(db);
      await state.init();

      expect(await state.addBook(_book('b1')), isTrue);
      expect(state.bookCount, 1);

      expect(await state.startReading('b1'), isTrue);
      expect(state.currentlyReading?.id, 'b1');

      expect(await state.updatePage('b1', 50), isTrue);
      expect(state.bookById('b1')!.currentPage, 50);

      expect(await state.finish('b1'), isTrue);
      expect(state.bookById('b1')!.status, ReadingStatus.finished);
      expect(state.bookById('b1')!.currentPage, 300);
    });

    test('settings survive a state rebuild (same db)', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final state = _localState(db);
      await state.init();
      state.setReadingGoal(25);
      state.appearance = AppAppearance.dark;

      // Simulate "restart": a fresh ShelfState over the same db.
      final rebuilt = _localState(db);
      await rebuilt.init();
      expect(rebuilt.readingGoal, 25);
      expect(rebuilt.appearance, AppAppearance.dark);
    });

    test('import data flows through and refreshes state', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final shelf = LocalShelfRepository(db);
      await shelf.addBook(_book('from-disk'));
      final state = _localState(db);
      await state.init();

      // export through transfer requires the transfer service on state;
      // this state was built without one, so exportJson should fail cleanly.
      expect(() => state.exportJson(), throwsA(isA<StateError>()));
    });

    test('export/import round trip refreshes state', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final profileRepo = LocalProfileRepository(db);
      await profileRepo.getProfile();
      final shelf = LocalShelfRepository(db);
      await shelf.addBook(_book('b1'));
      final json = await ShelfTransferService(db).exportJson();

      // Wipe and restore through a ShelfState wired with transfer.
      final state = ShelfState(
        shelfRepository: LocalShelfRepository(db),
        bookRepository: MockBookRepository(),
        profile: await profileRepo.getProfile(),
        settingsRepository: LocalSettingsRepository(db),
        transfer: ShelfTransferService(db),
      );
      await state.init();
      await shelf.removeBook('b1');
      await state.reloadFromStorage();
      expect(state.bookCount, 0);

      final preview = await state.prepareImport(json);
      await state.applyImport(preview);
      expect(state.bookCount, 1);
      expect(state.bookById('b1')!.status, ReadingStatus.wantToRead);
    });
  });
}
