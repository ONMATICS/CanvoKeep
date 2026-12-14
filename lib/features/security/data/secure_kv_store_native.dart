import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'secure_kv_store_contract.dart';

/// Android: Keystore-backed EncryptedSharedPreferences.
/// iOS: Keychain, `first_unlock_this_device`.
class FlutterSecureKvStore implements SecureKeyValueStore {
  FlutterSecureKvStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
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
