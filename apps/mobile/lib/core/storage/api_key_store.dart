import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Contract key name (CONTRACTS §8).
const String apiKeyStorageKey = 'api_ninjas_api_key';

abstract class ApiKeyStore {
  Future<String?> read();
  Future<void> save(String apiKey);
  Future<void> clear();
}

/// Android-backed secure storage. The key is never rendered in the UI,
/// written to logs, bundled in source, or sent anywhere but the API header.
class SecureApiKeyStore implements ApiKeyStore {
  SecureApiKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    final value = await _storage.read(key: apiKeyStorageKey);
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> save(String apiKey) =>
      _storage.write(key: apiKeyStorageKey, value: apiKey.trim());

  @override
  Future<void> clear() => _storage.delete(key: apiKeyStorageKey);
}
