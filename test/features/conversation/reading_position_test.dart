import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/data/repositories/reading_position_repository.dart';
import 'package:chat_archive/features/conversation/application/reading_position_saver.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  group('ReadingPositionRepository', () {
    late TestEnv env;
    late ReadingPositionRepository repo;

    setUp(() {
      env = TestEnv.create();
      repo = ReadingPositionRepository(env.db);
    });
    tearDown(() => env.dispose());

    test('returns null before anything is saved', () async {
      final id = await seedConversation(env, count: 3);
      expect(await repo.lastReadMessageId(id), isNull);
    });

    test('save upserts a single row per conversation', () async {
      final id = await seedConversation(env, count: 3);
      final first = await messageIdForSeq(env, id, 0);
      final second = await messageIdForSeq(env, id, 2);

      await repo.save(id, first);
      await repo.save(id, second);

      expect(await repo.lastReadMessageId(id), second);
      expect(await env.db.select(env.db.readingPositions).get(), hasLength(1));
    });

    test('deleting the conversation removes its position', () async {
      final id = await seedConversation(env, count: 3);
      await repo.save(id, await messageIdForSeq(env, id, 1));

      await env.repo.deleteConversation(id);

      expect(await env.db.select(env.db.readingPositions).get(), isEmpty);
    });
  });

  group('ReadingPositionSaver', () {
    test('debounces bursts into a single write of the last value', () async {
      final writes = <int>[];
      final saver = ReadingPositionSaver(
        conversationId: 1,
        debounce: const Duration(milliseconds: 40),
        write: (conversationId, messageId) async => writes.add(messageId),
      );

      for (var i = 0; i < 100; i++) {
        saver.update(i);
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(writes, [99]);
      saver.dispose();
    });

    test('does not rewrite an unchanged position', () async {
      final writes = <int>[];
      final saver = ReadingPositionSaver(
        conversationId: 1,
        debounce: const Duration(milliseconds: 20),
        write: (conversationId, messageId) async => writes.add(messageId),
      );

      saver.update(5);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      saver.update(5);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(writes, [5]);
      saver.dispose();
    });

    test('flush writes immediately and dispose flushes pending work', () async {
      final writes = <int>[];
      final saver = ReadingPositionSaver(
        conversationId: 1,
        debounce: const Duration(seconds: 30),
        write: (conversationId, messageId) async => writes.add(messageId),
      );

      saver.update(7);
      await saver.flush();
      saver.update(8);
      saver.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(writes, [7, 8]);
    });

    test('a failing write is retried on the next update', () async {
      var attempts = 0;
      final writes = <int>[];
      final saver = ReadingPositionSaver(
        conversationId: 1,
        debounce: const Duration(milliseconds: 10),
        write: (conversationId, messageId) async {
          attempts++;
          if (attempts == 1) throw StateError('disk busy');
          writes.add(messageId);
        },
      );

      saver.update(3);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      saver.update(3);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(writes, [3]);
      saver.dispose();
    });
  });
}
