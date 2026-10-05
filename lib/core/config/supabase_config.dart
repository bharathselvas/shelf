/// Runtime configuration for the Supabase infrastructure boundary.
///
/// Values arrive via `--dart-define` (or `--dart-define-from-file`), never
/// from Dart source, so local credentials are never committed:
///
/// ```bash
/// cp dart-define.example.json dart-define.json  # then fill in real values
/// flutter run --dart-define-from-file=dart-define.json
/// ```
///
/// Only the **public publishable key** belongs here. `service_role`, database
/// passwords and JWT secrets must never enter the Flutter app.
class SupabaseConfig {
  /// The public project URL, e.g. `https://xyzcompany.supabase.co`.
  final Uri url;

  /// The public publishable client key. Safe to embed: RLS still applies.
  final String publishableKey;

  const SupabaseConfig({required this.url, required this.publishableKey});

  /// Loads configuration from explicit arguments or, by default, the
  /// `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY` dart-defines (with legacy
  /// `SUPABASE_ANON_KEY` accepted as a fallback).
  ///
  /// Returns `null` when neither value is provided — backend unconfigured,
  /// the app keeps running on the in-memory backend. Throws
  /// [SupabaseConfigException] when configuration is partial or malformed,
  /// so a typo fails fast instead of silently running unconfigured.
  ///
  /// Exception messages name fields only, never values.
  static SupabaseConfig? tryLoad({
    String? url,
    String? publishableKey,
    String? anonKey,
  }) {
    final rawUrl = (url ?? const String.fromEnvironment('SUPABASE_URL'))
        .trim();
    final rawKey =
        (publishableKey ??
                const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'))
            .trim();
    // Legacy fallback: the package renamed anonKey -> publishableKey.
    final effectiveKey = rawKey.isNotEmpty
        ? rawKey
        : (anonKey ?? const String.fromEnvironment('SUPABASE_ANON_KEY'))
              .trim();

    if (rawUrl.isEmpty && effectiveKey.isEmpty) return null;
    if (rawUrl.isEmpty) {
      throw const SupabaseConfigException(
        'SUPABASE_URL is missing (a client key was provided).',
      );
    }
    if (effectiveKey.isEmpty) {
      throw const SupabaseConfigException(
        'SUPABASE_PUBLISHABLE_KEY is missing (SUPABASE_URL was provided).',
      );
    }
    final parsed = Uri.tryParse(rawUrl);
    if (parsed == null ||
        !parsed.hasScheme ||
        (parsed.scheme != 'https' && parsed.scheme != 'http')) {
      throw const SupabaseConfigException(
        'SUPABASE_URL is not a valid http(s) URL.',
      );
    }
    return SupabaseConfig(url: parsed, publishableKey: effectiveKey);
  }
}

/// Invalid Supabase configuration. Carries field names only — never values.
class SupabaseConfigException implements Exception {
  final String message;

  const SupabaseConfigException(this.message);

  @override
  String toString() => 'SupabaseConfigException: $message';
}
