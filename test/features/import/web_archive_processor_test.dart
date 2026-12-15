import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:chat_archive/features/import/data/import_row_mapper.dart';
import 'package:chat_archive/features/import/data/web_archive_processor.dart';
import 'package:chat_archive/features/import/domain/chat_parser.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> zipBytes(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(
      ArchiveFile.bytes(entry.key, Uint8List.fromList(entry.value)),
    );
  }
  return ZipEncoder().encode(archive);
}

void main() {
  test('extracts a WhatsApp chat and media from browser ZIP bytes', () {
    final bytes = zipBytes({
      'WhatsApp Chat with Sam.txt': utf8.encode(
        '6/22/26, 3:53 PM - Sam: hello\n'
        '6/22/26, 3:54 PM - Sam: IMG-0001.jpg (file attached)',
      ),
      'IMG-0001.jpg': [1, 2, 3],
    });

    final extracted = const WebArchiveProcessor().extract(bytes);

    expect(extracted.chatTitle, 'Sam');
    expect(extracted.media['img-0001.jpg']!.bytes, [1, 2, 3]);

    final lines = const LineSplitter().convert(
      utf8.decode(extracted.chatBytes),
    );
    final parser = ChatParser(dateOrder: ChatParser.detectDateOrder(lines));
    final messages = parser.parse(lines).toList();
    final rows = messages
        .map(
          (message) => importRowFromParsed(
            message,
            (name) => extracted.media[name.toLowerCase()] == null
                ? null
                : const ImportMediaReference(
                    relativePath: 'chats/1/media/IMG-0001.jpg',
                    sizeBytes: 3,
                  ),
          ),
        )
        .toList();

    expect(rows, hasLength(2));
    expect(rows.first.body, 'hello');
    expect(rows.last.media!.relativePath, 'chats/1/media/IMG-0001.jpg');
  });

  test('rejects corrupt ZIP bytes', () {
    expect(
      () => const WebArchiveProcessor().extract([1, 2, 3, 4]),
      throwsA(
        isA<ImportException>().having(
          (error) => error.code,
          'code',
          ImportErrorCode.corruptArchive,
        ),
      ),
    );
  });

  test('rejects unsafe archive paths', () {
    final bytes = zipBytes({
      'WhatsApp Chat with Sam.txt': utf8.encode('6/22/26, 3:53 PM - Sam: hi'),
      '../evil.txt': [1],
    });

    expect(
      () => const WebArchiveProcessor().extract(bytes),
      throwsA(
        isA<ImportException>().having(
          (error) => error.code,
          'code',
          ImportErrorCode.unsafePath,
        ),
      ),
    );
  });

  test('rejects an archive without a WhatsApp chat text file', () {
    final bytes = zipBytes({
      'IMG-0001.jpg': [1, 2, 3],
    });

    expect(
      () => const WebArchiveProcessor().extract(bytes),
      throwsA(
        isA<ImportException>().having(
          (error) => error.code,
          'code',
          ImportErrorCode.noChatFile,
        ),
      ),
    );
  });

  test('rejects an empty ZIP archive as missing chat text', () {
    final bytes = zipBytes({});

    expect(
      () => const WebArchiveProcessor().extract(bytes),
      throwsA(
        isA<ImportException>().having(
          (error) => error.code,
          'code',
          ImportErrorCode.noChatFile,
        ),
      ),
    );
  });
}
