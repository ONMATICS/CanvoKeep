import 'dart:io';
import 'dart:typed_data';

import 'package:chat_archive/data/repositories/avatar_repository.dart';
import 'package:chat_archive/features/avatars/application/avatar_service.dart';
import 'package:chat_archive/features/avatars/domain/avatar_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/phase7_fakes.dart';
import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late AvatarRepository repository;
  late FakeAvatarProcessor processor;
  late AvatarService service;
  late int chat;
  var tick = 0;

  setUp(() async {
    env = TestEnv.create();
    repository = AvatarRepository(env.db);
    processor = FakeAvatarProcessor();
    tick = 0;
    service = AvatarService(
      storage: env.storage,
      repository: repository,
      processor: processor,
      clock: () => DateTime.fromMicrosecondsSinceEpoch(1000000 + tick++),
    );
    chat = await seedConversation(env, count: 2, name: 'Chat');
    env.storage.conversationDir(chat).createSync(recursive: true);
  });
  tearDown(() => env.dispose());

  File avatarFile(String? reference) =>
      resolveAvatarFile(env.storage, reference)!;

  test(
    'a chosen image is stored privately and referenced by a relative path',
    () async {
      await service.setFromImageBytes(chat, Uint8List.fromList([1, 2, 3]));

      final reference = (await repository.get(chat))!;
      expect(p.posix.isAbsolute(reference), isFalse);
      expect(reference.startsWith('chats/$chat/avatar/'), isTrue);
      expect(avatarFile(reference).readAsBytesSync(), processor.result);
      expect(parseAvatarRef(reference), isA<PhotoAvatarRef>());
    },
  );

  test('changing the avatar deletes the previous photo', () async {
    await service.setFromImageBytes(chat, Uint8List.fromList([1]));
    final first = avatarFile((await repository.get(chat))!);

    await service.setFromImageBytes(chat, Uint8List.fromList([2]));
    final second = avatarFile((await repository.get(chat))!);

    expect(first.existsSync(), isFalse);
    expect(second.existsSync(), isTrue);
    expect(second.path, isNot(first.path));
  });

  test(
    'choosing a built-in avatar replaces and removes a stored photo',
    () async {
      await service.setFromImageBytes(chat, Uint8List.fromList([1]));
      final photo = avatarFile((await repository.get(chat))!);

      await service.setBuiltIn(chat, 'rocket');

      expect(await repository.get(chat), 'builtin:rocket');
      expect(photo.existsSync(), isFalse);
    },
  );

  test('an unknown built-in avatar is rejected without changes', () async {
    await service.setBuiltIn(chat, 'paw');

    await expectLater(service.setBuiltIn(chat, 'unicorn'), throwsArgumentError);
    expect(await repository.get(chat), 'builtin:paw');
  });

  test(
    'removing the avatar clears the reference and deletes the photo',
    () async {
      await service.setFromImageBytes(chat, Uint8List.fromList([1]));
      final photo = avatarFile((await repository.get(chat))!);

      await service.remove(chat);

      expect(await repository.get(chat), isNull);
      expect(photo.existsSync(), isFalse);
      expect(
        parseAvatarRef(await repository.get(chat)),
        isA<InitialsAvatarRef>(),
      );
    },
  );

  test('removing when there is no avatar is harmless', () async {
    await expectLater(service.remove(chat), completes);
    expect(await repository.get(chat), isNull);
  });

  test('an image that cannot be processed changes nothing', () async {
    await service.setFromImageBytes(chat, Uint8List.fromList([1]));
    final before = await repository.get(chat);
    processor.error = const AvatarImageException('bad image');

    await expectLater(
      service.setFromImageBytes(chat, Uint8List.fromList([2])),
      throwsA(isA<AvatarImageException>()),
    );

    expect(await repository.get(chat), before);
    expect(avatarFile(before).existsSync(), isTrue);
    expect(
      Directory(p.join(env.storage.conversationDir(chat).path, 'avatar'))
          .listSync(),
      hasLength(1),
    );
  });

  test(
    'imported media is never touched, even if referenced by mistake',
    () async {
      final media =
          File(
              p.join(
                env.storage.conversationDir(chat).path,
                'media',
                'IMG-1.jpg',
              ),
            )
            ..createSync(recursive: true)
            ..writeAsBytesSync([5, 5, 5]);
      await repository.set(chat, 'chats/$chat/media/IMG-1.jpg');

      await service.remove(chat);
      await service.setBuiltIn(chat, 'leaf');

      expect(media.existsSync(), isTrue);
      expect(media.readAsBytesSync(), [5, 5, 5]);
    },
  );

  group('picking', () {
    test(
      'stores the picked image and always cleans up the picker cache',
      () async {
        final picker = FakeAvatarPicker()..bytes = Uint8List.fromList([1, 2]);

        expect(await service.pickAndSet(chat, picker), isTrue);

        expect(picker.cleaned, isTrue);
        expect(await repository.get(chat), isNotNull);
      },
    );

    test('cancelling the picker changes nothing', () async {
      final picker = FakeAvatarPicker();

      expect(await service.pickAndSet(chat, picker), isFalse);

      expect(picker.cleaned, isTrue);
      expect(await repository.get(chat), isNull);
      expect(processor.calls, 0);
    });

    test('a picker error is reported and the cache is still cleaned', () async {
      final picker = FakeAvatarPicker()..error = StateError('permission');

      await expectLater(service.pickAndSet(chat, picker), throwsStateError);

      expect(picker.cleaned, isTrue);
    });
  });

  test(
    'deleting the conversation removes its avatar with the rest of its files',
    () async {
      await service.setFromImageBytes(chat, Uint8List.fromList([1]));

      await env.repo.deleteConversation(chat);
      await env.storage.deleteConversation(chat);

      expect(env.storage.conversationDir(chat).existsSync(), isFalse);
    },
  );
}
