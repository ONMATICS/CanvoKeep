import 'dart:io';

import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/info/application/storage_usage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  late PrivateStorage storage;
  late StorageUsageService service;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('wa_storage_test_');
    storage = PrivateStorage(tmp);
    service = StorageUsageService(storage);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void write(String relative, int bytes) {
    File(p.join(tmp.path, relative))
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(bytes, 1));
  }

  test('a conversation with no files uses nothing', () async {
    final usage = await service.breakdown(1);

    expect(usage.total, 0);
  });

  test(
    'sums files exactly and splits attachments, thumbnails and other',
    () async {
      write('chats/1/media/a.jpg', 1000);
      write('chats/1/media/b.opus', 2500);
      write('chats/1/media/nested/c.pdf', 300);
      write('chats/1/thumbs/1.jpg', 40);
      write('chats/1/thumbs/2.png', 60);
      write('chats/1/avatar/avatar_1.jpg', 25);

      final usage = await service.breakdown(1);

      expect(usage.attachments, 3800);
      expect(usage.thumbnails, 100);
      expect(usage.other, 25);
      expect(usage.total, 3925);
    },
  );

  test('other conversations are not counted', () async {
    write('chats/1/media/a.jpg', 100);
    write('chats/2/media/b.jpg', 900);
    write('chats/10/media/c.jpg', 7);

    expect((await service.breakdown(1)).total, 100);
    expect((await service.breakdown(2)).total, 900);
    expect((await service.breakdown(10)).total, 7);
  });

  test('empty files and folders count as zero', () async {
    Directory(p.join(tmp.path, 'chats', '1', 'media', 'empty'))
        .createSync(recursive: true);
    write('chats/1/media/zero.bin', 0);

    expect((await service.breakdown(1)).total, 0);
  });

  test(
    'symbolic links are not followed',
    () async {
      write('outside/big.bin', 5000);
      write('chats/1/media/real.jpg', 10);
      Link(p.join(tmp.path, 'chats', '1', 'media', 'link.bin'))
          .createSync(p.join(tmp.path, 'outside', 'big.bin'));

      final usage = await service.breakdown(1);

      expect(usage.total, 10);
    },
    skip: Platform.isWindows
        ? 'Symbolic links need elevated rights on Windows'
        : false,
  );

  test('reflects deletions', () async {
    write('chats/1/media/a.jpg', 100);
    write('chats/1/media/b.jpg', 200);
    expect((await service.breakdown(1)).total, 300);

    File(p.join(tmp.path, 'chats', '1', 'media', 'a.jpg')).deleteSync();

    expect((await service.breakdown(1)).total, 200);
  });
}
