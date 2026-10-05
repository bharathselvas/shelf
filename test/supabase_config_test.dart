import 'package:flutter_test/flutter_test.dart';

import 'package:shelf/core/config/supabase_config.dart';

/// Configuration-boundary validation. Uses injected values only — these tests
/// never read real credentials and never touch the network.
void main() {
  group('SupabaseConfig.tryLoad', () {
    test('absent configuration yields null (mock backend)', () {
      expect(
        SupabaseConfig.tryLoad(url: '', publishableKey: '', anonKey: ''),
        isNull,
      );
    });

    test('valid configuration is accepted', () {
      final config = SupabaseConfig.tryLoad(
        url: 'https://xyzcompany.supabase.co',
        publishableKey: 'public-publishable-key',
      );

      expect(config, isNotNull);
      expect(config!.url.host, 'xyzcompany.supabase.co');
      expect(config.publishableKey, 'public-publishable-key');
    });

    test('legacy anon key is accepted as a fallback', () {
      final config = SupabaseConfig.tryLoad(
        url: 'https://xyzcompany.supabase.co',
        anonKey: 'legacy-anon-key',
      );

      expect(config, isNotNull);
      expect(config!.publishableKey, 'legacy-anon-key');
    });

    test('publishable key takes precedence over legacy anon key', () {
      final config = SupabaseConfig.tryLoad(
        url: 'https://xyzcompany.supabase.co',
        publishableKey: 'new-key',
        anonKey: 'legacy-key',
      );

      expect(config!.publishableKey, 'new-key');
    });

    test('surrounding whitespace is trimmed', () {
      final config = SupabaseConfig.tryLoad(
        url: '  https://xyzcompany.supabase.co\n',
        publishableKey: '  public-publishable-key  ',
      );

      expect(config, isNotNull);
      expect(config!.url.toString(), 'https://xyzcompany.supabase.co');
    });

    test('missing URL is rejected and names the field', () {
      expect(
        () => SupabaseConfig.tryLoad(url: '', publishableKey: 'some-key'),
        throwsA(
          isA<SupabaseConfigException>().having(
            (e) => e.message,
            'message',
            contains('SUPABASE_URL'),
          ),
        ),
      );
    });

    test('missing key is rejected and names the field', () {
      expect(
        () => SupabaseConfig.tryLoad(
          url: 'https://xyzcompany.supabase.co',
          publishableKey: '  ',
        ),
        throwsA(
          isA<SupabaseConfigException>().having(
            (e) => e.message,
            'message',
            contains('SUPABASE_PUBLISHABLE_KEY'),
          ),
        ),
      );
    });

    test('malformed URL is rejected', () {
      for (final bad in ['not-a-url', 'ftp://files.example.com', '://x']) {
        expect(
          () =>
              SupabaseConfig.tryLoad(url: bad, publishableKey: 'some-key'),
          throwsA(isA<SupabaseConfigException>()),
          reason: bad,
        );
      }
    });

    test('error messages never contain credential values', () {
      const sneakyUrl = 'ht!tp://sneaky-value';
      const sneakyKey = 'sneaky-key-value';
      try {
        SupabaseConfig.tryLoad(url: sneakyUrl, publishableKey: sneakyKey);
        fail('expected a SupabaseConfigException');
      } on SupabaseConfigException catch (e) {
        expect(e.toString(), isNot(contains(sneakyUrl)));
        expect(e.toString(), isNot(contains(sneakyKey)));
      }
    });
  });
}
