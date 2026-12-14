abstract class SettingsStore {
  Future<Map<String, Object?>> read();
  Future<void> write(Map<String, Object?> data);
}
