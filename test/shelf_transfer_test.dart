import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_profile_repository.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/data/local/local_book_content_repositories.dart';
import 'package:shelf/data/local/local_reading_goal_repository.dart';
import 'package:shelf/data/local/local_reading_session_repository.dart';
import 'package:shelf/data/local/local_settings_repository.dart';
import 'package:shelf/domain/models/reading_goal.dart';
import 'package:shelf/domain/models/reading_session.dart';
import 'package:shelf/data/transfer/shelf_transfer_service.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/book_extras.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/models/shelf_import.dart';
import 'package:shelf/app/state/shelf_state.dart';
import 'package:shelf/domain/models/user_profile.dart';

import 'helpers/mock/mock_book_repository.dart';
import 'helpers/sqlite3_test_bootstrap.dart';

Book _book(String id, {int totalPages = 300}) => Book(
  id: id,
  title: 'Book $id',
  author: 'Author $id',
  coverUrl: 'https://example.com/$id.jpg',
  synopsis: 'Synopsis $id',
  genres: const ['Fiction', 'Classics'],
  totalPages: totalPages,
);

void main() {
  setUpAll(ensureSqliteForTests);

  group('export', () {
    test('produces a versioned, identified payload', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      await LocalShelfRepository(db).addBook(_book('b1'));
      final transfer = ShelfTransferService(db);

      final json = await transfer.exportJson(
        exportedAt: DateTime.utc(2026, 10, 6, 12),
      );
      expect(json, contains('"format": "shelf"'));
      expect(json, contains('"version": 5'));
      expect(json, contains('"exportedAt": "2026-10-06T12:00:00'));
      expect(json, contains('"books"'));
      expect(json, contains('"shelf"'));
      expect(json, contains('"profile"'));
      expect(json, contains('"settings"'));
      // Every section this build persists is present in the backup.
      for (final section in [
        '"sessions"',
        '"goals"',
        '"notes"',
        '"bookmarks"',
        '"quotes"',
        '"personalQuotes"',
        '"reviews"',
      ]) {
        expect(json, contains(section), reason: section);
      }
    });

    test('never contains credential material', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final transfer = ShelfTransferService(db);
      final json = await transfer.exportJson();
      for (final needle in [
        'token',
        'secret',
        'password',
        'apiKey',
        'authorization',
        'refresh',
      ]) {
        expect(json.toLowerCase(), isNot(contains(needle)));
      }
    });
  });

  group('import: valid payload restores the database', () {
    test('round trip', () async {
      final source = openInMemoryShelfDatabase();
      await LocalProfileRepository(source).getProfile();
      await LocalShelfRepository(source).addBook(
        _book('b1').withAcquisitionDetails(
          source: 'From Mira',
          price: 12.99,
          currency: 'EUR',
          acquiredDate: DateTime(2026, 1, 4),
        ),
      );
      final content = LocalBookQuoteRepository(source);
      await content.addQuote(
        Quote(
          id: 'book-quote',
          bookId: 'b1',
          text: 'Book line',
          isFavorite: true,
          createdAt: DateTime.utc(2026, 1, 2),
        ),
      );
      await content.addPersonalQuote(
        PersonalQuote(
          id: 'personal-quote',
          text: 'My own line',
          isFavorite: true,
          createdAt: DateTime.utc(2026, 1, 3),
        ),
      );
      final shelf = LocalShelfRepository(source);
      await shelf.updateStatus('b1', ReadingStatus.reading);
      await shelf.updateProgress('b1', 120);
      final json = await ShelfTransferService(source)
          .exportJson(exportedAt: DateTime.utc(2026, 1, 1));
      source.dispose();

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final transfer = ShelfTransferService(target);
      final preview = transfer.parseImport(json);
      expect(preview.bookCount, 1);
      expect(preview.shelfEntryCount, 1);
      expect(preview.quoteCount, 2);
      await transfer.applyImport(preview);

      final entries = await LocalShelfRepository(target).getShelf();
      expect(entries.length, 1);
      expect(entries.first.id, 'b1');
      expect(entries.first.status, ReadingStatus.reading);
      expect(entries.first.currentPage, 120);
      expect(entries.first.book.source, 'From Mira');
      expect(entries.first.book.price, 12.99);
      expect(entries.first.book.currency, 'EUR');
      expect(entries.first.book.acquiredDate, DateTime(2026, 1, 4));
      final restoredQuotes = LocalBookQuoteRepository(target);
      expect((await restoredQuotes.allQuotes()).single.isFavorite, isTrue);
      expect(
        (await restoredQuotes.allPersonalQuotes()).single.isFavorite,
        isTrue,
      );
    });

    test('every section survives export → import → export unchanged', () async {
      // Populates every section a backup carries, including non-ASCII text,
      // then checks the second export is byte-identical to the first. A field
      // the importer drops or rewrites shows up here as a diff.
      final source = openInMemoryShelfDatabase();
      await LocalProfileRepository(source).getProfile();
      final shelf = LocalShelfRepository(source);
      await shelf.addBook(
        _book('b1').withAcquisitionDetails(
          source: 'Librería Ñandú',
          price: 18.5,
          currency: 'EUR',
          acquiredDate: DateTime(2025, 12, 24),
        ),
      );
      await shelf.addBook(_book('b2', totalPages: 120));
      await shelf.updateStatus('b1', ReadingStatus.reading);
      await shelf.updateProgress('b1', 88);
      await shelf.updateStatus('b2', ReadingStatus.finished);
      await LocalReadingSessionRepository(source).addSession(
        ReadingSession(
          id: 's1',
          bookId: 'b1',
          startedAt: DateTime.utc(2026, 1, 5, 20),
          endedAt: DateTime.utc(2026, 1, 5, 20, 45),
          startPage: 40,
          endPage: 88,
        ),
      );
      await LocalReadingGoalRepository(source).upsertGoal(
        ReadingGoal(
          id: 'g1',
          type: ReadingGoalType.pagesPerMonth,
          target: 600,
          year: 2026,
          month: 1,
        ),
      );
      await LocalBookNoteRepository(source).addNote(
        Note(
          id: 'n1',
          bookId: 'b1',
          text: '“Café” — 读书 📚',
          page: 42,
          createdAt: DateTime.utc(2026, 1, 5, 21),
          updatedAt: DateTime.utc(2026, 1, 6, 8),
        ),
      );
      await LocalBookmarkRepository(source).addBookmark(
        Bookmark(
          id: 'm1',
          bookId: 'b1',
          page: 77,
          label: 'Chapter 4',
          createdAt: DateTime.utc(2026, 1, 5, 21, 30),
        ),
      );
      final quotes = LocalBookQuoteRepository(source);
      await quotes.addQuote(
        Quote(
          id: 'q1',
          bookId: 'b2',
          text: 'So it goes.',
          isFavorite: true,
          createdAt: DateTime.utc(2026, 1, 2),
        ),
      );
      await quotes.addPersonalQuote(
        PersonalQuote(
          id: 'pq1',
          text: 'Read slowly.',
          createdAt: DateTime.utc(2026, 1, 3),
        ),
      );
      await LocalBookReviewRepository(source).setReview(
        Review(
          bookId: 'b2',
          rating: 4,
          review: 'Short and sharp.',
          createdAt: DateTime.utc(2026, 1, 4),
        ),
      );
      final settings = LocalSettingsRepository(source);
      await settings.setReadingGoal(30);
      await settings.setAppearance('dark');

      final when = DateTime.utc(2026, 1, 7);
      final first = await ShelfTransferService(source)
          .exportJson(exportedAt: when);
      source.dispose();

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final transfer = ShelfTransferService(target);
      final preview = transfer.parseImport(first);
      expect(preview.bookCount, 2);
      expect(preview.quoteCount, 2);
      await transfer.applyImport(preview);

      final second = await transfer.exportJson(exportedAt: when);
      expect(jsonDecode(second), jsonDecode(first));
    });

    test('a malformed optional timestamp rejects the import', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      await LocalShelfRepository(db).addBook(_book('b1'));
      await LocalBookNoteRepository(db).addNote(
        Note(id: 'n1', bookId: 'b1', text: 'x', createdAt: DateTime.utc(2026)),
      );
      final transfer = ShelfTransferService(db);
      final payload =
          jsonDecode(await transfer.exportJson()) as Map<String, dynamic>;
      ((payload['notes'] as List).single as Map<String, dynamic>)['createdAt'] =
          'not a date';
      expect(
        () => transfer.parseImport(jsonEncode(payload)),
        throwsA(isA<ShelfImportException>()),
        reason: 'a corrupt date must not silently become "now"',
      );
    });

    test('v4 backups import acquisition fields with legacy defaults', () async {
      final source = openInMemoryShelfDatabase();
      addTearDown(source.dispose);
      await LocalShelfRepository(source).addBook(_book('legacy'));
      final exported = jsonDecode(
        await ShelfTransferService(source).exportJson(),
      ) as Map<String, dynamic>;
      exported['version'] = 4;
      final books = exported['books'] as List<dynamic>;
      final legacyBook = books.single as Map<String, dynamic>;
      legacyBook
        ..remove('source')
        ..remove('price')
        ..remove('currency')
        ..remove('acquiredDate');

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final transfer = ShelfTransferService(target);
      await transfer.applyImport(transfer.parseImport(jsonEncode(exported)));

      final restored = (await LocalShelfRepository(target).getEntry('legacy'))!;
      expect(restored.book.source, 'Bought');
      expect(restored.book.price, isNull);
      expect(restored.book.currency, 'USD');
      expect(restored.book.acquiredDate, isNull);
    });
  });

  group('import: invalid payloads are rejected', () {
    final cases = <String, String>{
      'invalid JSON': 'not json {',
      'wrong format': '{"format":"other","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[],"shelf":[],"settings":{"readingGoal":12,"appearance":"light"}}',
      'unsupported version': '{"format":"shelf","version":99,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[],"shelf":[],"settings":{"readingGoal":12,"appearance":"light"}}',
      'missing exportedAt': '{"format":"shelf","version":1,"profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[],"shelf":[]}',
      'missing profile fields': '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p"},"books":[],"shelf":[]}',
      'invalid enum': '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[{"id":"b1","title":"t","author":"a","coverUrl":"c","genres":[],"totalPages":100}],"shelf":[{"bookId":"b1","status":"archived","currentPage":0}]}',
      'invalid page number': '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","title":"x","name":"n","avatarUrl":"","memberSince":"2026"},"books":[{"id":"b1","title":"t","author":"a","coverUrl":"c","genres":[],"totalPages":100}],"shelf":[{"bookId":"b1","status":"reading","currentPage":500}]}',
      'duplicate book': '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[{"id":"b1","title":"t","author":"a","coverUrl":"c","genres":[],"totalPages":100},{"id":"b1","title":"t2","author":"a","coverUrl":"c","genres":[],"totalPages":100}],"shelf":[]}',
      'dangling book ref': '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"https://example.com/a.jpg","memberSince":"2026"},"books":[],"shelf":[{"bookId":"ghost","status":"reading","currentPage":0}]}',
    };

    for (final entry in cases.entries) {
      test(entry.key, () {
        final db = openInMemoryShelfDatabase();
        addTearDown(db.dispose);
        final transfer = ShelfTransferService(db);
        expect(
          () => transfer.parseImport(entry.value),
          throwsA(isA<ShelfImportException>()),
        );
      });
    }
  });

  group('transaction safety', () {
    test('a failed apply leaves existing data unchanged', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      final shelf = LocalShelfRepository(db);
      await shelf.addBook(_book('original'));

      // Bypass parseImport (which would reject it) and hand applyImport a
      // payload that violates a PRIMARY KEY mid-transaction — the DELETEs
      // already ran by then, so only a working ROLLBACK can keep the data.
      final data = ShelfImportData(
        profile: const UserProfile(
          id: 'p',
          name: 'n',
          avatarUrl: '',
          memberSince: '2026',
        ),
        books: [_book('new')],
        shelf: [
          ShelfBook(
            book: _book('new'),
            status: ReadingStatus.reading,
            currentPage: 10,
          ),
          ShelfBook(
            book: _book('new'),
            status: ReadingStatus.reading,
            currentPage: 20,
          ),
        ],
        readingGoal: 5,
        appearance: 'dark',
        exportedAt: DateTime.utc(2026),
      );
      try {
        await ShelfTransferService(db).applyImport(data);
        fail('expected applyImport to fail');
      } catch (_) {
        // expected
      }

      final entries = await shelf.getShelf();
      expect(entries.length, 1);
      expect(entries.first.id, 'original');
    });
  });

  group('profile round trip', () {
    test('an edited profile survives export and import', () async {
      final source = openInMemoryShelfDatabase();
      addTearDown(source.dispose);
      final profiles = LocalProfileRepository(
        source,
        now: () => DateTime(2019, 5, 4),
      );
      await profiles.getProfile();
      await profiles.saveProfile(
        (await profiles.getProfile()).copyWith(
          name: 'Sam Rivera',
          avatarUrl: 'https://example.com/sam.png',
        ),
      );

      final json = await ShelfTransferService(source)
          .exportJson(exportedAt: DateTime.utc(2026, 1, 1));
      expect(json, contains('Sam Rivera'));

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final transfer = ShelfTransferService(target);
      await transfer.applyImport(transfer.parseImport(json));

      final restored = await LocalProfileRepository(target).getProfile();
      expect(restored.name, 'Sam Rivera');
      expect(restored.avatarUrl, 'https://example.com/sam.png');
      expect(
        restored.memberSince,
        '2019-05-04',
        reason: 'the join date is part of the backup',
      );
    });

    test('application state reloads the imported profile', () async {
      final source = openInMemoryShelfDatabase();
      addTearDown(source.dispose);
      final sourceProfiles = LocalProfileRepository(
        source,
        now: () => DateTime(2019, 5, 4),
      );
      await sourceProfiles.getProfile();
      await sourceProfiles.saveProfile(
        (await sourceProfiles.getProfile()).copyWith(name: 'Imported Reader'),
      );
      final json = await ShelfTransferService(source)
          .exportJson(exportedAt: DateTime.utc(2026, 1, 1));

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final targetProfiles = LocalProfileRepository(target);
      final state = ShelfState(
        shelfRepository: LocalShelfRepository(target),
        bookRepository: MockBookRepository(),
        profile: await targetProfiles.getProfile(),
        profileRepository: targetProfiles,
        transfer: ShelfTransferService(target),
      );
      await state.init();
      expect(state.profile.name, 'Reader');

      final preview = await state.prepareImport(json);
      await state.applyImport(preview);

      expect(
        state.profile.name,
        'Imported Reader',
        reason: 'import replaces the profile row, so state must re-read it',
      );
    });
  });

  group('a backup with no profile', () {
    test('round trips, and keeps the reader who is importing it', () async {
      final source = openInMemoryShelfDatabase();
      addTearDown(source.dispose);
      // No LocalProfileRepository.getProfile() call: the table is empty, so the
      // export carries `"profile": null`.
      await LocalShelfRepository(source).addBook(_book('b1'));
      final json = await ShelfTransferService(source)
          .exportJson(exportedAt: DateTime.utc(2026, 1, 1));
      expect(json, contains('"profile": null'));

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final targetProfiles = LocalProfileRepository(target);
      await targetProfiles.getProfile();
      await targetProfiles.saveProfile(
        (await targetProfiles.getProfile()).copyWith(name: 'Existing Reader'),
      );

      final transfer = ShelfTransferService(target);
      final preview = transfer.parseImport(json);
      expect(preview.profile, isNull);
      await transfer.applyImport(preview);

      expect(
        (await LocalShelfRepository(target).getShelf()).single.id,
        'b1',
        reason: 'the library still imported',
      );
      expect(
        (await targetProfiles.getProfile()).name,
        'Existing Reader',
        reason: 'a backup with no profile must not erase the current identity',
      );
    });

    test('a malformed profile is still rejected', () async {
      final db = openInMemoryShelfDatabase();
      addTearDown(db.dispose);
      expect(
        () => ShelfTransferService(db).parseImport(
          '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z",'
          '"profile":{"id":"p"},"books":[],"shelf":[]}',
        ),
        throwsA(isA<ShelfImportException>()),
      );
    });
  });
}
