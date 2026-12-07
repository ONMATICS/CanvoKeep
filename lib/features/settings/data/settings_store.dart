import 'dart:convert';
import 'dart:io';

abstract class SettingsStore {
  Future<Map<String, Object?>> read();

  Future<void> write(Map<String, Object?> data);
}

class FileSettingsStore implements SettingsStore {
  FileSettingsStore(this.file);

  final File file;

  @override
  Future<Map<String, Object?>> read() async {
    try {
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) return Map<String, Object?>.from(decoded);
    } on FormatException {
      return {};
    }
    return {};
  }

  @override
  Future<void> write(Map<String, Object?> data) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(file.path);
  }
}
