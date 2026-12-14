import 'dart:io';

Future<String?> validateArchiveFile(String path) async {
  if (!path.toLowerCase().endsWith('.zip')) {
    return 'Only WhatsApp .zip exports can be imported.';
  }
  final file = File(path);
  if (!await file.exists()) return 'The selected file could not be found.';
  if (await file.length() < 22) {
    return 'The selected file is empty or too small to be a ZIP archive.';
  }

  final handle = await file.open();
  try {
    final head = await handle.read(4);
    if (head.length < 4 || head[0] != 0x50 || head[1] != 0x4B) {
      return 'This file is not a valid ZIP archive.';
    }
  } finally {
    await handle.close();
  }
  return null;
}
