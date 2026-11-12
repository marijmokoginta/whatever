import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure storage keys (CONTRACTS §8).
const String apiNinjasKeyStorageKey = 'api_ninjas_api_key';
const String azureTranslatorKeyStorageKey = 'azure_translator_key';
const String azureTranslatorRegionStorageKey = 'azure_translator_region';
const String quoteTargetLanguageStorageKey = 'quote_target_language';

/// Credential + preference contract. Values are trimmed; blank reads and
/// blank writes collapse to "unset" so callers never handle empty strings.
abstract class CredentialStore {
  Future<String?> read(String key);
  Future<void> save(String key, String value);
  Future<void> clear(String key);
}

/// Android-backed secure storage. Secrets are never rendered, logged,
/// bundled in source, or sent anywhere but the provider header.
class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    final value = (await _storage.read(key: key))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  @override
  Future<void> save(String key, String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return clear(key);
    return _storage.write(key: key, value: trimmed);
  }

  @override
  Future<void> clear(String key) => _storage.delete(key: key);
}
