import 'dart:typed_data';

Future<String?> validateArchiveFile(String path) async {
  final name = path.split('/').last;
  return validateArchiveBytes(name, Uint8List(0));
}

Future<String?> validateArchiveBytes(String name, List<int> bytes) async {
  if (!name.toLowerCase().endsWith('.zip')) {
    return 'Only WhatsApp .zip exports can be imported.';
  }
  if (bytes.length < 22) {
    return 'The selected file is empty or too small to be a ZIP archive.';
  }
  if (bytes[0] != 0x50 ||
      bytes[1] != 0x4B ||
      (bytes[2] != 0x03 && bytes[2] != 0x05 && bytes[2] != 0x07) ||
      (bytes[3] != 0x04 && bytes[3] != 0x06 && bytes[3] != 0x08)) {
    return 'This file is not a valid ZIP archive.';
  }
  return null;
}
