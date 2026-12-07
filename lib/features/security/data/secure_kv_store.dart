import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal key/value abstraction over platform secure storage so the lock
/// logic can be unit tested without a platform channel.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android: Keystore-backed EncryptedSharedPreferences.
/// iOS: Keychain, `first_unlock_this_device` (not synced to iCloud Keychain and
/// not restored onto another device).
///
/// `resetOnError` is intentionally left false. Silently resetting storage after
/// a decryption error would also erase the PIN and turn the lock off.
class FlutterSecureKvStore implements SecureKeyValueStore {
  FlutterSecureKvStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
