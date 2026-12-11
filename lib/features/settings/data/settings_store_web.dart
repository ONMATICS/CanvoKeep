abstract class SettingsStore {
  Future<Map<String, Object?>> read();
  Future<void> write(Map<String, Object?> data);
}

class MemorySettingsStore implements SettingsStore {
  Map<String, Object?> _data = const {};

  @override
  Future<Map<String, Object?>> read() async => Map<String, Object?>.from(_data);

  @override
  Future<void> write(Map<String, Object?> data) async {
    _data = Map<String, Object?>.from(data);
  }
}
