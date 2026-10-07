import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

/// The single authoritative Supabase initialization boundary.
///
/// Called exactly once from `main()` when configuration is present. Widgets,
/// application state and repositories must never initialize Supabase
/// themselves — future repository implementations receive the client through
/// the composition root, not by reaching for globals.
///
/// Idempotent: repeated calls return the existing client. State is tracked
/// locally rather than by probing `Supabase.instance`, whose uninitialized
/// access behavior differs between debug and release builds.
class SupabaseBackend {
  SupabaseBackend._();

  static bool _ready = false;

  static bool get isInitialized => _ready;

  static Future<SupabaseClient> initialize(SupabaseConfig config) async {
    if (!_ready) {
      await Supabase.initialize(
        url: config.url.toString(),
        publishableKey: config.publishableKey,
        authOptions: authOptions,
      );
      _ready = true;
    }
    return Supabase.instance.client;
  }

  /// The auth options this project initializes Supabase with.
  ///
  /// `detectSessionInUri` is what lets Supabase observe the Google OAuth deep
  /// link and exchange its authorization code for a session, so it is stated
  /// explicitly rather than left to the SDK default: the failure mode without
  /// it is silent and confusing, since sign-in appears to do nothing and the
  /// reader is stranded on the sign-in screen with no error.
  ///
  /// `authFlowType.pkce` pairs with a deep-link redirect and is the flow
  /// Supabase Auth expects for a native app.
  static const FlutterAuthClientOptions authOptions = FlutterAuthClientOptions(
    authFlowType: AuthFlowType.pkce,
    detectSessionInUri: true,
  );
}
