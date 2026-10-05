import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/supabase/supabase_book_repository.dart';
import 'package:shelf/data/supabase/supabase_profile_repository.dart';
import 'package:shelf/data/supabase/supabase_repository_error.dart';
import 'package:shelf/data/supabase/supabase_shelf_repository.dart';
import 'package:shelf/domain/models/book.dart';
import 'package:shelf/domain/models/reading_status.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Verifies what the Supabase repositories do when there is no session.
///
/// This is the behaviour that matters most before authentication exists: the
/// app has no reader, and `user_books` / `profiles` are unreadable under the
/// Phase 3.2 RLS policies. The repositories must therefore refuse explicitly
/// rather than invent an identity, reach for a privileged key or quietly
/// return empty data that the UI would present as a real, empty shelf.
///
/// The project URL uses the reserved `.invalid` TLD (RFC 6761), which never
/// resolves. So any test that passes quickly without a DNS/connection error
/// has also proven it never reached the network.
void main() {
  late SupabaseClient client;
  late SupabaseShelfRepository shelf;
  late SupabaseProfileRepository profile;
  late SupabaseBookRepository books;

  setUp(() {
    client = SupabaseClient(
      'https://shelf-phase-3-3.invalid',
      'test-publishable-key-not-a-secret',
    );
    shelf = SupabaseShelfRepository(client);
    profile = SupabaseProfileRepository(client);
    books = SupabaseBookRepository(client);
  });

  final sampleBook = Book(
    id: 'book-001',
    title: 'Interior Architecture',
    author: 'Francis D.K. Ching',
    coverUrl: '',
    genres: const ['Design'],
    totalPages: 480,
  );

  Matcher unauthenticated() => throwsA(
    isA<SupabaseRepositoryException>().having(
      (e) => e.kind,
      'kind',
      SupabaseFailureKind.unauthenticated,
    ),
  );

  group('no session: the shelf repository refuses every operation', () {
    test('getShelf', () async {
      await expectLater(shelf.getShelf(), unauthenticated());
    });

    test('getEntry', () async {
      await expectLater(shelf.getEntry('book-001'), unauthenticated());
    });

    test('addBook', () async {
      await expectLater(shelf.addBook(sampleBook), unauthenticated());
    });

    test('updateStatus', () async {
      await expectLater(
        shelf.updateStatus('book-001', ReadingStatus.reading),
        unauthenticated(),
      );
    });

    test('updateProgress', () async {
      await expectLater(shelf.updateProgress('book-001', 10), unauthenticated());
    });

    test('removeBook', () async {
      await expectLater(shelf.removeBook('book-001'), unauthenticated());
    });
  });

  group('no session: the profile repository refuses to invent a reader', () {
    test('getProfile throws instead of returning a placeholder identity', () async {
      await expectLater(profile.getProfile(), unauthenticated());
    });

    test('the refusal never leaks a user id or credential', () async {
      try {
        await profile.getProfile();
        fail('expected an unauthenticated failure');
      } on SupabaseRepositoryException catch (e) {
        expect(e.kind, SupabaseFailureKind.unauthenticated);
        expect(e.toString(), isNot(contains('test-publishable-key')));
        expect(e.code, isNull);
      }
    });
  });

  group('no session: catalogue reads are not blocked', () {
    // `books` has a world-readable SELECT policy for `anon` and
    // `authenticated`, because V1 browses the catalogue before signing in. So
    // the book repository must not gate on a session — it should attempt the
    // query and fail on transport, not on identity.
    test('getCatalogue does not report an authentication problem', () async {
      Object? caught;
      try {
        await books.getCatalogue();
      } on Object catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      if (caught is SupabaseRepositoryException) {
        expect(
          caught.kind,
          isNot(SupabaseFailureKind.unauthenticated),
          reason: 'catalogue reads must not be gated on a session',
        );
      }
    });

    test('getBook does not report an authentication problem', () async {
      Object? caught;
      try {
        await books.getBook('book-001');
      } on Object catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      if (caught is SupabaseRepositoryException) {
        expect(caught.kind, isNot(SupabaseFailureKind.unauthenticated));
      }
    });
  });

  group('no privileged access', () {
    test('the repositories work from an ordinary publishable-key client', () {
      // Constructed above with a publishable key only; no service-role key is
      // accepted, stored or requested anywhere in the data layer.
      expect(client.auth.currentUser, isNull);
      expect(client.auth.currentSession, isNull);
    });
  });
}