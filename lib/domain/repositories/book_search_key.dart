/// What a test request with an API key found out.
enum ApiKeyCheck { valid, invalid, notEnabled, quotaExceeded, unreachable }

/// A book provider that accepts the reader's own API key.
abstract class ApiKeyConfigurable {
  /// The reader's key. Empty searches without one.
  set userApiKey(String key);

  /// Tries [key] with one small request. Never stores it.
  Future<ApiKeyCheck> validateApiKey(String key);
}
