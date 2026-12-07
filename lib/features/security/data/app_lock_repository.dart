import 'dart:convert';

import '../domain/app_lock_models.dart';
import 'secure_kv_store.dart';

/// Reads and writes all app-lock material through [SecureKeyValueStore].
/// Parse errors surface as exceptions so the controller can fail closed.
class AppLockRepository {
  AppLockRepository(this._store);

  static const String settingsKey = 'app_lock.settings.v1';
  static const String pinKey = 'app_lock.pin.v1';
  static const String attemptsKey = 'app_lock.attempts.v1';

  final SecureKeyValueStore _store;

  Future<AppLockSettings> loadSettings() async {
    final raw = await _store.read(settingsKey);
    if (raw == null) return const AppLockSettings();
    return AppLockSettings.fromJson(_decode(raw));
  }

  Future<void> saveSettings(AppLockSettings settings) =>
      _store.write(settingsKey, jsonEncode(settings.toJson()));

  Future<PinRecord?> loadPinRecord() async {
    final raw = await _store.read(pinKey);
    if (raw == null) return null;
    return PinRecord.fromJson(_decode(raw));
  }

  Future<void> savePinRecord(PinRecord record) =>
      _store.write(pinKey, jsonEncode(record.toJson()));

  Future<void> deletePinRecord() => _store.delete(pinKey);

  Future<AttemptState> loadAttempts() async {
    final raw = await _store.read(attemptsKey);
    if (raw == null) return AttemptState.none;
    return AttemptState.fromJson(_decode(raw));
  }

  Future<void> saveAttempts(AttemptState state) {
    if (state.failedAttempts == 0 && state.lockoutDurationMs == 0) {
      return _store.delete(attemptsKey);
    }
    return _store.write(attemptsKey, jsonEncode(state.toJson()));
  }

  /// Removes only app-lock keys, never other secure-storage entries.
  Future<void> clearAll() async {
    await _store.delete(pinKey);
    await _store.delete(settingsKey);
    await _store.delete(attemptsKey);
  }

  Map<String, dynamic> _decode(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid secure record');
    }
    return decoded;
  }
}
