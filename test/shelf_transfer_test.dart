import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_profile_repository.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/data/transfer/shelf_transfer_service.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:shelf/domain/models/shelf_book.dart';
import 'package:shelf/domain/models/shelf_import.dart';
import 'package:shelf/domain/models/user_profile.dart';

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
      expect(json, contains('"version": 3'));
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
      await LocalShelfRepository(source).addBook(_book('b1'));
      final shelf = LocalShelfRepository(source);
      await shelf.updateStatus('b1', ReadingStatus.reading);
      await shelf.updateProgress('b1', 120);
      final json = await ShelfTransferService(source).exportJson(
        exportedAt: DateTime.utc(2026, 1, 1),
      );
      source.dispose();

      final target = openInMemoryShelfDatabase();
      addTearDown(target.dispose);
      final transfer = ShelfTransferService(target);
      final preview = transfer.parseImport(json);
      expect(preview.bookCount, 1);
      expect(preview.shelfEntryCount, 1);
      await transfer.applyImport(preview);

      final entries = await LocalShelfRepository(target).getShelf();
      expect(entries.length, 1);
      expect(entries.first.id, 'b1');
      expect(entries.first.status, ReadingStatus.reading);
      expect(entries.first.currentPage, 120);
    });
  });

  group('import: invalid payloads are rejected', () {
    final cases = <String, String>{
      'invalid JSON': 'not json {',
      'wrong format':
          '{"format":"other","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[],"shelf":[],"settings":{"readingGoal":12,"appearance":"light"}}',
      'unsupported version':
          '{"format":"shelf","version":99,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[],"shelf":[],"settings":{"readingGoal":12,"appearance":"light"}}',
      'missing exportedAt':
          '{"format":"shelf","version":1,"profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[],"shelf":[]}',
      'missing profile fields':
          '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p"},"books":[],"shelf":[]}',
      'invalid enum':
          '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[{"id":"b1","title":"t","author":"a","coverUrl":"c","genres":[],"totalPages":100}],"shelf":[{"bookId":"b1","status":"archived","currentPage":0}]}',
      'invalid page number':
          '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","title":"x","name":"n","avatarUrl":"","memberSince":"2026"},"books":[{"id":"b1","title":"t","author":"a","coverUrl":"c","genres":[],"totalPages":100}],"shelf":[{"bookId":"b1","status":"reading","currentPage":500}]}',
      'duplicate book':
          '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"","memberSince":"2026"},"books":[{"id":"b1","title":"t","author":"a","coverUrl":"c","genres":[],"totalPages":100},{"id":"b1","title":"t2","author":"a","coverUrl":"c","genres":[],"totalPages":100}],"shelf":[]}',
      'dangling book ref':
          '{"format":"shelf","version":1,"exportedAt":"2026-01-01T00:00:00Z","profile":{"id":"p","name":"n","avatarUrl":"https://example.com/a.jpg","memberSince":"2026"},"books":[],"shelf":[{"bookId":"ghost","status":"reading","currentPage":0}]}',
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
}
