import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/message_repository.dart';
import 'package:chat_archive/features/conversation/application/thumbnail_service.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:path/path.dart' as p;

import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestEnv env;
  late MessageRepository messages;
  late ThumbnailService service;

  setUp(() {
    env = TestEnv.create();
    messages = MessageRepository(env.db);
    service = ThumbnailService(storage: env.storage, messages: messages);
  });
  tearDown(() => env.dispose());

  Future<(int, ChatAttachment)> seedImage(
    String filename,
    List<int>? bytes, {
    String? pathOverride,
  }) async {
    late String relative;
    final id = await seedRows(env, (cid) {
      relative = pathOverride ?? p.posix.join('chats', '$cid', 'media', filename);
      return [
        ImportRow(
          seq: 0,
          sentAt: DateTime.utc(2026, 3, 1),
          kind: MessageKind.media,
          body: '',
          sender: 'A',
          media: ImportMedia(
            originalFilename: filename,
            kind: MediaKind.image,
            availability: Availability.available,
            relativePath: relative,
            sizeBytes: bytes?.length,
          ),
        ),
      ];
    });
    if (bytes != null) {
      final file = env.storage.resolve(relative);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
    }
    final attachment = (await messages.latest(id)).items.single.attachment!;
    return (id, attachment);
  }

  List<int> png(int w, int h) => img.encodePng(img.Image(width: w, height: h));
  List<int> jpg(int w, int h) => img.encodeJpg(img.Image(width: w, height: h));

  test('creates a downscaled PNG thumbnail and records its path', () async {
    final (id, attachment) = await seedImage('photo.png', png(1000, 600));

    final result = await service.ensure(id, attachment);

    expect(result.status, ThumbnailStatus.ready);
    expect(result.file!.path.endsWith('.png'), isTrue);
    expect(img.decodePng(result.file!.readAsBytesSync())!.width, 480);

    final row = await env.db.select(env.db.mediaAttachments).getSingle();
    expect(row.thumbnailPath, p.posix.join('chats', '$id', 'thumbs', '${attachment.id}.png'));
  });

  test('creates a JPEG thumbnail for JPEG sources', () async {
    final (id, attachment) = await seedImage('photo.jpg', jpg(900, 900));

    final result = await service.ensure(id, attachment);

    expect(result.status, ThumbnailStatus.ready);
    expect(result.file!.path.endsWith('.jpg'), isTrue);
    expect(img.decodeJpg(result.file!.readAsBytesSync())!.width, 480);
  });

  test('does not upscale small images', () async {
    final (id, attachment) = await seedImage('tiny.png', png(100, 80));

    final result = await service.ensure(id, attachment);

    expect(img.decodePng(result.file!.readAsBytesSync())!.width, 100);
  });

  test('reuses an existing thumbnail', () async {
    final (id, attachment) = await seedImage('photo.png', png(800, 800));
    final first = await service.ensure(id, attachment);
    final stamp = first.file!.lastModifiedSync();

    final second = await ThumbnailService(storage: env.storage, messages: messages).ensure(id, attachment);

    expect(second.status, ThumbnailStatus.ready);
    expect(second.file!.lastModifiedSync(), stamp);
  });

  test('concurrent requests for one attachment share the same work', () async {
    final (id, attachment) = await seedImage('photo.png', png(800, 800));

    final results = await Future.wait([
      service.ensure(id, attachment),
      service.ensure(id, attachment),
      service.ensure(id, attachment),
    ]);

    expect(results.every((r) => r.status == ThumbnailStatus.ready), isTrue);
  });

  test('a missing file is reported as missing', () async {
    final (id, attachment) = await seedImage('gone.png', null);

    final result = await service.ensure(id, attachment);

    expect(result.status, ThumbnailStatus.missing);
  });

  test('a path escaping private storage is rejected and nothing is written outside', () async {
    final (id, attachment) = await seedImage('x.png', null, pathOverride: '../../outside.png');

    final result = await service.ensure(id, attachment);

    expect(result.status, ThumbnailStatus.invalid);
    expect(File(p.join(env.tmp.path, 'outside.png')).existsSync(), isFalse);
  });

  test('a corrupted image fails once and is not retried', () async {
    final (id, attachment) = await seedImage('broken.png', List.filled(64, 3));

    final first = await service.ensure(id, attachment);
    final second = await service.ensure(id, attachment);

    expect(first.status, ThumbnailStatus.failed);
    expect(second.status, ThumbnailStatus.failed);
    final row = await env.db.select(env.db.mediaAttachments).getSingle();
    expect(row.thumbnailPath, isNull);
  });
}
