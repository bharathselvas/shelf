// Generates a realistic seed library for on-device verification.
//
// A fixture producer, not a test — it asserts nothing, so it lives outside
// `test/` and is never picked up by `flutter test`.
//
//   flutter test tool/generate_seed_backup.dart
//
// It writes both a versioned JSON backup (importable through
// Settings > Import library) and a raw SQLite database (which can be copied
// straight into a device's app directory, for when the file picker cannot be
// used). Both land in `build/verification/`, which is git-ignored.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/data/local/local_database.dart';
import 'package:shelf/data/local/local_reading_session_repository.dart';
import 'package:shelf/data/local/local_shelf_repository.dart';
import 'package:shelf/data/transfer/shelf_transfer_service.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_session.dart';

import '../test/helpers/sqlite3_test_bootstrap.dart';

Book _book(
  String id,
  String title,
  String author, {
  int pages = 300,
  List<String> genres = const ['Fiction'],
  String? publisher,
  String? synopsis,
}) => Book(
  id: id,
  title: title,
  author: author,
  coverUrl: '',
  genres: genres,
  totalPages: pages,
  publisher: publisher,
  synopsis: synopsis,
);

void main() {
  setUpAll(ensureSqliteForTests);

  test('writes a seed backup', () async {
    final db = openInMemoryShelfDatabase();
    addTearDown(db.dispose);
    final shelf = LocalShelfRepository(db);
    final sessions = LocalReadingSessionRepository(db);

    final books = [
      _book(
        'atomic',
        'Atomic Habits',
        'James Clear',
        pages: 320,
        genres: ['Self improvement', 'Productivity'],
        publisher: 'Avery',
        synopsis: 'A practical guide to building good habits.',
      ),
      _book(
        'dune',
        'Dune',
        'Frank Herbert',
        pages: 412,
        genres: ['Science fiction'],
        publisher: 'Chilton',
      ),
      _book(
        'clean',
        'Clean Code',
        'Robert C. Martin',
        pages: 464,
        genres: ['Programming'],
        publisher: 'Prentice Hall',
      ),
      _book(
        'ikigai',
        'Ikigai',
        'Hector Garcia',
        pages: 240,
        genres: ['Self help'],
        publisher: 'Portfolio',
      ),
      _book(
        'silent',
        'The Silent Patient',
        'Alex Michaelides',
        pages: 336,
        genres: ['Thriller'],
        publisher: 'Pan Books',
      ),
    ];
    for (final b in books) {
      await shelf.addBook(b);
    }

    // A fortnight of sessions, so the heatmap, calendar and charts all have
    // something real to show.
    final base = DateTime.utc(2026, 10, 1, 8);
    var page = 0;
    var n = 0;
    for (var day = 0; day < 14; day++) {
      if (day % 3 == 2) continue; // some rest days
      final count = 1 + (day % 2);
      for (var k = 0; k < count; k++) {
        final start = base.add(Duration(days: day, hours: k * 3));
        await sessions.addSession(
          ReadingSession(
            id: 'seed-${n++}',
            bookId: books[n % books.length].id,
            startedAt: start,
            endedAt: start.add(Duration(minutes: 25 + (n % 5) * 7)),
            startPage: page,
            endPage: page + 12 + (n % 9),
          ),
        );
        page += 12 + (n % 9);
      }
    }

    final json = await ShelfTransferService(db)
        .exportJson(exportedAt: DateTime.utc(2026, 10, 15, 12));

    final out = Directory('build/verification');
    if (!out.existsSync()) out.createSync(recursive: true);

    final jsonFile = File('${out.path}/shelf-seed.json');
    jsonFile.writeAsStringSync(json);

    // Also write the raw database, so a device can be seeded without going
    // through the file picker (DocumentsUI does not index .json files).
    // `VACUUM INTO` writes a consistent copy, but refuses to overwrite.
    final dbFile = File('${out.path}/shelf-seed.db');
    if (dbFile.existsSync()) dbFile.deleteSync();
    db.execute("VACUUM INTO '${dbFile.path}'");

    // ignore: avoid_print
    print('seed written: ${json.length} bytes, $n sessions -> ${out.path}');
  });
}
