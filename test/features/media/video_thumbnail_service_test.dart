import 'dart:io';

import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/message_repository.dart';
import 'package:chat_archive/features/conversation/application/thumbnail_service.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:chat_archive/features/media/application/video_thumbnail_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/media_fakes.dart';
import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late MessageRepository messages;

  setUp(() {
    env = TestEnv.create();
    messages = MessageRepository(env.db);
  });
  tearDown(() => env.dispose());

  VideoThumbnailService serviceWith(FakeFrameExtractor extractor) => VideoThumbnailService(
        storage: env.storage,
        messages: messages,
        extractor: extractor,
      );

  Future<(int, ChatAttachment)> seedVideo({bool onDisk = true, String? pathOverride}) async {
    late String relative;
    final id = await seedRows(env, (cid) {
      relative = pathOverride ?? p.posix.join('chats', '$cid', 'media', 'clip.mp4');
      return [
        ImportRow(
          seq: 0,
          sentAt: DateTime.utc(2026, 3, 1),
          kind: MessageKind.media,
          body: '',
          sender: 'A',
          media: ImportMedia(
            originalFilename: 'clip.mp4',
            kind: MediaKind.video,
            availability: Availability.available,
            relativePath: relative,
            sizeBytes: 4,
          ),
        ),
      ];
    });
    if (onDisk) {
      final file = env.storage.resolve(relative);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync([0, 1, 2, 3]);
    }
    return (id, (await messages.latest(id)).items.single.attachment!);
  }

  test('creates a JPEG thumbnail and records its path', () async {
    final extractor = FakeFrameExtractor();
    final (id, attachment) = await seedVideo();

    final result = await serviceWith(extractor).ensure(id, attachment);

    expect(result.status, ThumbnailStatus.ready);
    expect(result.file!.existsSync(), isTrue);
    expect(result.file!.path.endsWith('${attachment.id}.jpg'), isTrue);
    final row = await env.db.select(env.db.mediaAttachments).getSingle();
    expect(row.thumbnailPath, p.posix.join('chats', '$id', 'thumbs', '${attachment.id}.jpg'));
    expect(File('${result.file!.path}.part.jpg').existsSync(), isFalse);
  });

  test('reuses an existing thumbnail without calling the extractor', () async {
    final first = FakeFrameExtractor();
    final (id, attachment) = await seedVideo();
    await serviceWith(first).ensure(id, attachment);

    final second = FakeFrameExtractor();
    final result = await serviceWith(second).ensure(id, attachment);

    expect(result.status, ThumbnailStatus.ready);
    expect(second.calls, 0);
  });

  test('concurrent requests share one extraction', () async {
    final extractor = FakeFrameExtractor();
    final (id, attachment) = await seedVideo();
    final service = serviceWith(extractor);

    final results = await Future.wait([
      service.ensure(id, attachment),
      service.ensure(id, attachment),
      service.ensure(id, attachment),
    ]);

    expect(results.every((r) => r.status == ThumbnailStatus.ready), isTrue);
    expect(extractor.calls, 1);
  });

  test('a missing video file is reported as missing', () async {
    final extractor = FakeFrameExtractor();
    final (id, attachment) = await seedVideo(onDisk: false);

    final result = await serviceWith(extractor).ensure(id, attachment);

    expect(result.status, ThumbnailStatus.missing);
    expect(extractor.calls, 0);
  });

  test('a path escaping private storage is rejected', () async {
    final extractor = FakeFrameExtractor();
    final (id, attachment) = await seedVideo(onDisk: false, pathOverride: '../../outside.mp4');

    final result = await serviceWith(extractor).ensure(id, attachment);

    expect(result.status, ThumbnailStatus.invalid);
    expect(extractor.calls, 0);
  });

  test('an extractor that finds no frame fails once and is not retried', () async {
    final extractor = FakeFrameExtractor(result: false);
    final (id, attachment) = await seedVideo();
    final service = serviceWith(extractor);

    final first = await service.ensure(id, attachment);
    final second = await service.ensure(id, attachment);

    expect(first.status, ThumbnailStatus.failed);
    expect(second.status, ThumbnailStatus.failed);
    expect(extractor.calls, 1);
    expect((await env.db.select(env.db.mediaAttachments).getSingle()).thumbnailPath, isNull);
  });

  test('an extractor that throws is handled', () async {
    final extractor = FakeFrameExtractor(error: StateError('codec'));
    final (id, attachment) = await seedVideo();

    final result = await serviceWith(extractor).ensure(id, attachment);

    expect(result.status, ThumbnailStatus.failed);
  });
}
