import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/data/supabase/supabase_error_translator.dart';
import 'package:shelf/data/supabase/supabase_repository_error.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The repository boundary is the only place that knows about Supabase error
/// types, so its classification is what the rest of the app reasons about.
/// These tests pin that mapping, including the decision to drop the values
/// PostgREST can echo back.
void main() {
  SupabaseFailureKind kindOf(String? code) {
    return SupabaseErrorTranslator.translate(
      PostgrestException(message: 'failed', code: code),
    ).kind;
  }

  group('database integrity failures', () {
    test('a duplicate primary key is a conflict', () {
      // What `addBook` relies on for "already shelved".
      expect(kindOf('23505'), SupabaseFailureKind.conflict);
    });

    test('a CHECK violation is a conflict', () {
      // current_page > page_count.
      expect(kindOf('23514'), SupabaseFailureKind.conflict);
    });

    test('a foreign key violation is not-found', () {
      expect(kindOf('23503'), SupabaseFailureKind.notFound);
    });

    test("PostgREST's no-rows code is not-found", () {
      expect(kindOf('PGRST116'), SupabaseFailureKind.notFound);
    });
  });

  group('transport failures are retryable, not data errors', () {
    test('connection exceptions', () {
      expect(kindOf('08006'), SupabaseFailureKind.network);
      expect(kindOf('08001'), SupabaseFailureKind.network);
    });

    test('shutdown and resource exhaustion', () {
      expect(kindOf('57P01'), SupabaseFailureKind.network);
      expect(kindOf('53000'), SupabaseFailureKind.network);
    });

    test('a deadlock is retryable', () {
      expect(kindOf('40P01'), SupabaseFailureKind.network);
    });
  });

  group('everything else is unexpected', () {
    test('an insufficient privilege error', () {
      expect(kindOf('42501'), SupabaseFailureKind.unexpected);
    });

    test('a syntax-level server error', () {
      expect(kindOf('42601'), SupabaseFailureKind.unexpected);
    });

    test('a missing code', () {
      expect(kindOf(null), SupabaseFailureKind.unexpected);
    });

    test('an unrecognised code', () {
      expect(kindOf('ZZ999'), SupabaseFailureKind.unexpected);
    });

    test('an arbitrary Dart object', () {
      final translated = SupabaseErrorTranslator.translate(StateError('boom'));
      expect(translated.kind, SupabaseFailureKind.unexpected);
    });
  });

  group('auth failures', () {
    test('an AuthException becomes unauthenticated', () {
      final translated = SupabaseErrorTranslator.translate(
        const AuthException('JWT expired'),
      );
      expect(translated.kind, SupabaseFailureKind.unauthenticated);
    });
  });

  group('translation is stable and leaks nothing', () {
    test('an already-translated exception passes through unchanged', () {
      const original = SupabaseRepositoryException(
        SupabaseFailureKind.conflict,
        'duplicate',
        code: '23505',
      );
      expect(
        identical(SupabaseErrorTranslator.translate(original), original),
        isTrue,
      );
    });

    test('the Postgres code is preserved for diagnosis', () {
      final translated = SupabaseErrorTranslator.translate(
        const PostgrestException(message: 'dup', code: '23505'),
      );
      expect(translated.code, '23505');
      expect(translated.toString(), contains('23505'));
    });

    test('row values echoed in details are dropped, not propagated', () {
      // A CHECK violation reports the offending row in `detail`, which would
      // carry the reader's user id and book ids into a log or a crash report.
      const leaking = PostgrestException(
        message: 'violates check constraint "user_books_page_check"',
        code: '23514',
        details: 'Failing row contains (user_id, book_id, current_page)',
        hint: 'Try changing user_books.current_page',
      );

      final translated = SupabaseErrorTranslator.translate(leaking);

      // `details` and `hint` are dropped: they embed the offending row.
      expect(translated.toString(), isNot(contains('Failing row')));
      expect(translated.toString(), isNot(contains('Try changing')));
      // The constraint name in `message` is retained: it names a schema object,
      // not a reader's data, and is what makes the failure diagnosable.
      expect(translated.toString(), contains('user_books_page_check'));
      expect(translated.code, '23514');
    });

    test('toString names the kind so logs stay readable', () {
      const exception = SupabaseRepositoryException(
        SupabaseFailureKind.network,
        'unreachable',
      );
      expect(exception.toString(), contains('network'));
      expect(exception.toString(), startsWith('SupabaseRepositoryException'));
    });
  });
}