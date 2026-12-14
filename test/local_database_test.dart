import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/local/local_book_repository.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_profile_repository.dart';
import 'package:shelf/data/local/local_settings_repository.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';

import 'package:sqlite3/sqlite3.dart';

import 'helpers/sqlite3_test_bootstrap.dart';

Book _book(String id, {int totalPages = 300}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  synopsis: 'Synopsis $id',
  genres: const ['Fiction'],
  totalPages: totalPages,
);

void main() {
  setUpAll(ensureSqliteForTests);

  group('CRUD', () {
    test(
      'acquisition details persist and page-count edits clamp progress',
      () async {
        final db = openInMemoryShelfDatabase();
        addTearDown(db.dispose);
        final shelf = LocalShelfRepository(db);
        await shelf.addBook(_book('acquisition'));
        await shelf.updateStatus('acquisition', ReadingStatus.reading);
        await shelf.updateProgress('acquisition', 250);

        expect(
          await shelf.updateBookAcquisition(
            bookId: 'acquisition',
            source: 'Book Club',
            price: 8.5,
            currency: 'CAD',
            acquiredDate: DateTime(2026, 9, 3),
          ),
          isTrue,
        );
        expect(await shelf.updateTotalPages('acquisition', 180), isTrue);

        final entry = (await shelf.getEntry('acquisition'))!;
        expect(entry.book.source, 'Book Club');
        expect(entry.book.price, 8.5);
        expect(entry.book.currency, 'CAD');
        expect(entry.book.acquiredDate, DateTime(2026, 9, 3));
        expect(entry.book.totalPages, 180);
        expect(entry.currentPage, 180);
      },
    );

    test('cover refresh changes only the stored cover URL', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final shelf = LocalShelfRepository(db);
      await shelf.addBook(_book('cover'));
      await shelf.updateStatus('cover', ReadingStatus.reading);
      await shelf.updateProgress('cover', 42);

      expect(
        await shelf.updateBookCover('cover', 'https://example.com/fresh.jpg'),
        isTrue,
      );
      final entry = await shelf.getEntry('cover');
      expect(entry!.book.coverUrl, 'https://example.com/fresh.jpg');
      expect(entry.status, ReadingStatus.reading);
      expect(entry.currentPage, 42);
      expect(entry.book.title, 'Book cover');
      expect(
        await shelf.updateBookCover('missing', 'https://example.com/x.jpg'),
        isFalse,
      );
    });

    test('add/get/update/remove round trip', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final shelf = LocalShelfRepository(db);

      expect(await shelf.getShelf(), isEmpty);
      expect(await shelf.addBook(_book('b1')), isTrue);
      expect(await shelf.addBook(_book('b1')), isFalse); // duplicate

      var entry = await shelf.getEntry('b1');
      expect(entry!.status, ReadingStatus.wantToRead);
      expect(entry.currentPage, 0);

      expect(await shelf.updateStatus('b1', ReadingStatus.reading), isTrue);
      entry = await shelf.getEntry('b1');
      expect(entry!.status, ReadingStatus.reading);

      expect(await shelf.updateProgress('b1', 42), isTrue);
      entry = await shelf.getEntry('b1');
      expect(entry!.currentPage, 42);

      // Progress is clamped by the domain invariant.
      expect(await shelf.updateProgress('b1', 9999), isTrue);
      entry = await shelf.getEntry('b1');
      expect(entry!.currentPage, 300);

      expect(await shelf.updateStatus('b1', ReadingStatus.finished), isTrue);
      entry = await shelf.getEntry('b1');
      expect(entry!.currentPage, 300); // snapped by invariant

      expect(await shelf.removeBook('b1'), isTrue);
      expect(await shelf.getEntry('b1'), isNull);
      expect(await shelf.getShelf(), isEmpty);
    });

    test('empty shelf on a fresh database', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      expect(await LocalShelfRepository(db).getShelf(), isEmpty);
    });

    test('book catalogue search over local books', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final shelf = LocalShelfRepository(db);
      final books = LocalBookRepository(db);
      await shelf.addBook(_book('alpha'));
      await shelf.addBook(_book('beta'));
      expect((await books.getCatalogue()).map((b) => b.id), ['alpha', 'beta']);
      expect((await books.searchBooks('alph')).first.id, 'alpha');
      expect(await books.getBook('beta'), isNotNull);
    });
  });

  group('reading status transitions', () {
    test('WANT_TO_READ -> READING -> FINISHED keeps invariants', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final shelf = LocalShelfRepository(db);
      await shelf.addBook(_book('b'));

      await shelf.updateStatus('b', ReadingStatus.reading);
      await shelf.updateProgress('b', 100);
      await shelf.updateStatus('b', ReadingStatus.finished);
      final entry = await shelf.getEntry('b');
      expect(entry!.status, ReadingStatus.finished);
      expect(entry.currentPage, entry.totalPages);

      await shelf.updateStatus('b', ReadingStatus.wantToRead);
      final reset = await shelf.getEntry('b');
      expect(reset!.currentPage, 0);
    });
  });

  group('restart persistence', () {
    test('data survives closing and reopening the same file', () async {
      final dir = await Directory.systemTemp.createTemp('shelf_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      // First session: write.
      var db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      await LocalShelfRepository(db).addBook(_book('persisted'));
      await LocalShelfRepository(db)
          .updateStatus('persisted', ReadingStatus.reading);
      await LocalShelfRepository(db).updateProgress('persisted', 17);
      db.dispose();

      // Second session: read.
      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      final entries = await LocalShelfRepository(db).getShelf();
      expect(entries.length, 1);
      expect(entries.first.id, 'persisted');
      expect(entries.first.status, ReadingStatus.reading);
      expect(entries.first.currentPage, 17);
      db.dispose();
    });
  });

  group('v1 to v2 migration', () {
    test('existing rows are preserved, new columns are null', () async {
      final dir = await Directory.systemTemp.createTemp('shelf_v1_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/shelf.db');

      // Hand-build a V1 database.
      var db = sqlite3.open(file.path);
      db.execute('''
        CREATE TABLE books (
          id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL,
          cover_url TEXT NOT NULL, synopsis TEXT, genres TEXT NOT NULL,
          total_pages INTEGER NOT NULL)''');
      db.execute('''CREATE TABLE shelf_entries (
          book_id TEXT PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
          status TEXT NOT NULL, current_page INTEGER NOT NULL)''');
      db.execute(
        "INSERT INTO books VALUES ('old', 'Old Book', 'Someone', 'c.jpg', NULL, '[]', 200)",
      );
      db.execute("INSERT INTO shelf_entries VALUES ('old', 'reading', 42)");
      db.execute('PRAGMA user_version = 1');
      db.dispose();

      // Migrate and read.
      db = sqlite3.open(file.path);
      migrateShelfDatabase(db);
      final shelf = LocalShelfRepository(db);
      final entry = await shelf.getEntry('old');
      expect(entry, isNotNull);
      expect(entry!.currentPage, 42);
      expect(entry.status, ReadingStatus.reading);
      expect(entry.totalPages, 200);
      expect(entry.publisher, isNull);
      expect(entry.isbn13, isNull);
      expect(entry.buyLink, isNull);
      expect(entry.book.source, 'Bought');
      expect(entry.book.price, isNull);
      expect(entry.book.currency, 'USD');
      expect(entry.book.acquiredDate, isNull);
      db.dispose();
    });
  });

  group('profile and settings', () {
    test('default profile is materialized once', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final repo = LocalProfileRepository(db);
      final first = await repo.getProfile();
      final second = await repo.getProfile();
      expect(first.id, 'local-user');
      expect(second.id, 'local-user');
    });

    test(
      'a new profile is dated from the clock, not a build-time constant',
      () async {
        final db = openInMemoryShelfDatabase();
        addTearDown(db.dispose);
        // A clock the build cannot know about: any hardcoded year fails here.
        final repo = LocalProfileRepository(
          db,
          now: () => DateTime(2011, 7, 4),
        );
        final profile = await repo.getProfile();
        expect(profile.memberSince, '2011-07-04');
        expect(profile.memberSinceYear, '2011');
      },
    );

    test(
      'a renamed profile survives reopening the row and keeps its join date',
      () async {
        final db = openInMemoryShelfDatabase();
        addTearDown(db.dispose);
        final repo = LocalProfileRepository(
          db,
          now: () => DateTime(2011, 7, 4),
        );
        final created = await repo.getProfile();

        await repo.saveProfile(
          created.copyWith(
            name: '  Sam Rivera  ',
            avatarUrl: '  https://example.com/a.png  ',
          ),
        );

        final stored = await LocalProfileRepository(db).getProfile();
        expect(stored.name, 'Sam Rivera');
        expect(stored.avatarUrl, 'https://example.com/a.png');
        expect(stored.memberSince, '2011-07-04');
      },
    );

    test('saving a profile refuses a blank name', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final repo = LocalProfileRepository(db);
      final profile = await repo.getProfile();
      await expectLater(
        repo.saveProfile(profile.copyWith(name: '   ')),
        throwsArgumentError,
      );
      expect((await repo.getProfile()).name, isNot('   '));
    });

    test('settings round-trip with defaults', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final settings = LocalSettingsRepository(db);
      var s = await settings.getSettings();
      expect(s.readingGoal, 12);
      expect(s.appearance, 'light');
      await settings.setReadingGoal(20);
      await settings.setAppearance('dark');
      s = await settings.getSettings();
      expect(s.readingGoal, 20);
      expect(s.appearance, 'dark');
    });

    test('quote-card author and mark persist, with defaults', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final settings = LocalSettingsRepository(db);
      var s = await settings.getSettings();
      expect(s.personalQuoteAuthor, '');
      expect(s.quoteCardShowMark, isTrue);
      await settings.setPersonalQuoteAuthor('Bharath');
      await settings.setQuoteCardShowMark(false);
      s = await settings.getSettings();
      expect(s.personalQuoteAuthor, 'Bharath');
      expect(s.quoteCardShowMark, isFalse);

      await settings.setPersonalQuoteAuthorFor('q1', 'Rumi');
      await settings.setPersonalQuoteAuthorFor('q2', 'Hafiz');
      s = await settings.getSettings();
      expect(s.personalQuoteAuthors, {'q1': 'Rumi', 'q2': 'Hafiz'});
      expect(s.personalQuoteAuthor, 'Bharath', reason: 'default untouched');
      await settings.setPersonalQuoteAuthorFor('q1', '');
      s = await settings.getSettings();
      expect(s.personalQuoteAuthors, {'q2': 'Hafiz'});
    });
  });
}
