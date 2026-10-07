import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'helpers/mock/mock_book_repository.dart';
import 'helpers/mock/mock_profile_repository.dart';
import 'helpers/mock/mock_shelf_repository.dart';
import 'package:shelf/data/supabase/supabase_book_repository.dart';
import 'package:shelf/data/supabase/supabase_profile_repository.dart';
import 'package:shelf/data/supabase/supabase_shelf_repository.dart';
import 'package:shelf/domain/repositories/book_repository.dart';
import 'package:shelf/domain/repositories/profile_repository.dart';
import 'package:shelf/domain/repositories/shelf_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Guards the two properties Phase 3.3 has to keep true as backends multiply:
/// both implementations satisfy the same contracts, and neither the domain nor
/// the feature layer learns that Supabase exists.
void main() {
  // Points at the reserved `.invalid` TLD (RFC 6761), so it can never resolve.
  // These assertions only inspect types; no request is ever made.
  final client = SupabaseClient(
    'https://shelf-architecture-test.invalid',
    'test-publishable-key-not-a-secret',
  );

  group('both backends satisfy the same domain contracts', () {
    // Compile-time assertions: the suite fails to build if an implementation
    // drifts from its contract, which is the check that matters most when the
    // composition root may pick either one.
    test('BookRepository', () {
      expect(MockBookRepository(), isA<BookRepository>());
      expect(SupabaseBookRepository(client), isA<BookRepository>());
    });

    test('ShelfRepository', () {
      expect(MockShelfRepository(), isA<ShelfRepository>());
      expect(SupabaseShelfRepository(client), isA<ShelfRepository>());
    });

    test('ProfileRepository', () {
      expect(const MockProfileRepository(), isA<ProfileRepository>());
      expect(SupabaseProfileRepository(client), isA<ProfileRepository>());
    });
  });

  group('dependency direction', () {
    test('the domain layer imports neither Flutter nor Supabase', () {
      expect(_mentioning('lib/domain', 'package:flutter'), isEmpty);
      expect(_mentioning('lib/domain', 'dart:ui'), isEmpty);
      expect(_mentioning('lib/domain', 'supabase'), isEmpty);
    });

    test('no feature file imports Supabase', () {
      expect(_mentioning('lib/features', 'supabase'), isEmpty);
    });

    test('no application-state file imports Supabase', () {
      expect(_mentioning('lib/app', 'supabase'), isEmpty);
    });

    test('the domain layer has no persistence or cloud dependencies', () {
      expect(_mentioning('lib/domain', 'sqlite3'), isEmpty);
      expect(_mentioning('lib/domain', 'package:shelf/data'), isEmpty);
    });

    test('features never touch the data layer directly', () {
      expect(_mentioning('lib/features', 'package:shelf/data'), isEmpty);
      expect(_mentioning('lib/features', 'sqlite3'), isEmpty);
    });

    test('application state never touches SQL directly', () {
      expect(_mentioning('lib/app', 'sqlite3'), isEmpty);
    });

    test('Supabase is confined to the data layer, core config and the root', () {
      // The allowlist is the architecture: the data layer implements the
      // contracts, core/config owns initialization, main() wires them together.
      const allowed = {
        'lib/data/supabase/supabase_auth_repository.dart',
        'lib/data/supabase/supabase_book_repository.dart',
        'lib/data/supabase/supabase_shelf_repository.dart',
        'lib/data/supabase/supabase_profile_repository.dart',
        'lib/data/supabase/supabase_auth_context.dart',
        'lib/data/supabase/supabase_error_translator.dart',
        'lib/data/supabase/supabase_repository_error.dart',
        'lib/data/supabase/mappers/book_mapper.dart',
        'lib/data/supabase/mappers/shelf_book_mapper.dart',
        'lib/data/supabase/mappers/profile_mapper.dart',
        'lib/core/config/supabase_backend.dart',
        'lib/core/config/supabase_config.dart',
        'lib/main.dart',
      };

      final offenders = _mentioning('lib', 'supabase')
          .where((path) => !allowed.contains(path))
          .toList();

      expect(offenders, isEmpty);
    });

    test('the production build ships no mock catalogue', () {
      // Mock data was removed from `lib/`; tests use the static fixture
      // under test/fixtures instead of a runtime fake backend.
      expect(Directory('lib/data/mock').existsSync(), isFalse);
    });
  });
}

/// Dart source files under [directory] whose contents mention [needle].
List<String> _mentioning(String directory, String needle) {
  final found = <String>[];
  for (final entity in Directory(directory).listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    if (entity.readAsStringSync().contains(needle)) found.add(entity.path);
  }
  found.sort();
  return found;
}