import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

List<int> buildZipBytes(Map<String, List<int>> files) {
  final archive = Archive();
  files.forEach((name, bytes) {
    archive.addFile(ArchiveFile.bytes(name, Uint8List.fromList(bytes)));
  });
  return ZipEncoder().encode(archive);
}

String sampleChat() => [
      '6/22/26, 3:53 PM - Epilogue 📜: Hello world',
      '6/22/26, 3:54 PM - Sam: multi',
      'line message',
      '6/22/26, 3:55 PM - Sam: IMG-0001.jpg (file attached)',
      '6/22/26, 3:56 PM - Epilogue 📜: PTT-0002.opus (file attached)',
      '6/22/26, 3:57 PM - Messages and calls are end-to-end encrypted.',
    ].join('\n');

List<int> chatBytes(String text) => utf8.encode(text);

Iterable<String> generatedChatLines(int count) sync* {
  final base = DateTime.utc(2026, 1, 1);
  for (var i = 0; i < count; i++) {
    final t = base.add(Duration(minutes: i));
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final ampm = t.hour < 12 ? 'AM' : 'PM';
    final minute = t.minute.toString().padLeft(2, '0');
    final sender = i.isEven ? 'Alice' : 'Bob 😀';
    final body = i % 1000 == 999 ? 'IMG-${i ~/ 1000}.jpg (file attached)' : 'message number $i';
    yield '${t.month}/${t.day}/${t.year % 100}, $hour:$minute $ampm - $sender: $body';
  }
}

File writeBytes(Directory dir, String name, List<int> bytes) {
  final file = File('${dir.path}${Platform.pathSeparator}$name');
  file.writeAsBytesSync(bytes);
  return file;
}
