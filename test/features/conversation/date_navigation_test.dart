import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/message_navigation_repository.dart';
import 'package:chat_archive/features/conversation/application/conversation_controller.dart';
import 'package:chat_archive/features/conversation/application/conversation_view.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

ImportRow msg(int seq, DateTime at, [String? body]) => ImportRow(
      seq: seq,
      sentAt: at,
      kind: MessageKind.text,
      body: body ?? 'm$seq',
      sender: 'A',
    );

void main() {
  late TestEnv env;
  late MessageNavigationRepository navigation;
  late int chat;

  setUp(() async {
    env = TestEnv.create();
    navigation = MessageNavigationRepository(env.db);
    chat = await seedRows(
      env,
      (_) => [
        msg(0, DateTime.utc(2026, 3, 1, 9)),
        msg(1, DateTime.utc(2026, 3, 1, 12)),
        msg(2, DateTime.utc(2026, 3, 1, 18)),
        msg(3, DateTime.utc(2026, 3, 3, 10)),
        msg(4, DateTime.utc(2026, 3, 10, 8)),
        msg(5, DateTime.utc(2026, 3, 10, 20)),
      ],
    );
  });
  tearDown(() => env.dispose());

  Future<int> idOf(int seq) => messageIdForSeq(env, chat, seq);

  group('lookup', () {
    test('an exact date goes to the first message of that day', () async {
      final result = await navigation.lookup(chat, DateTime.utc(2026, 3, 1));

      expect(result.kind, DateJumpKind.exact);
      expect(result.messageId, await idOf(0));
      expect(result.messageDate, DateTime.utc(2026, 3, 1, 9));
    });

    test('ignores the time part of the date', () async {
      final result = await navigation.lookup(chat, DateTime.utc(2026, 3, 10, 23, 59));

      expect(result.kind, DateJumpKind.exact);
      expect(result.messageId, await idOf(4));
    });

    test('a day without messages goes to the closest earlier message', () async {
      final gap = await navigation.lookup(chat, DateTime.utc(2026, 3, 2));
      final later = await navigation.lookup(chat, DateTime.utc(2026, 3, 7));

      expect(gap.kind, DateJumpKind.earlier);
      expect(gap.messageId, await idOf(2));
      expect(later.kind, DateJumpKind.earlier);
      expect(later.messageId, await idOf(3));
    });

    test('a date after the last message goes to the last message', () async {
      final result = await navigation.lookup(chat, DateTime.utc(2026, 4, 1));

      expect(result.kind, DateJumpKind.earlier);
      expect(result.messageId, await idOf(5));
    });

    test('a date before the chat starts reports the first message', () async {
      final result = await navigation.lookup(chat, DateTime.utc(2026, 2, 1));

      expect(result.kind, DateJumpKind.beforeStart);
      expect(result.messageId, isNull);
      expect(result.firstMessageId, await idOf(0));
      expect(result.firstMessageDate, DateTime.utc(2026, 3, 1, 9));
    });

    test('an empty conversation has nothing to jump to', () async {
      final empty = await seedConversation(env, count: 0, name: 'Empty');

      expect((await navigation.lookup(empty, DateTime.utc(2026, 3, 1))).kind, DateJumpKind.empty);
    });

    test('equal timestamps resolve by sequence', () async {
      final tied = await seedRows(
        env,
        (_) => [for (var i = 0; i < 4; i++) msg(i, DateTime.utc(2026, 5, 5, 9))],
        name: 'Tied',
      );

      final result = await navigation.lookup(tied, DateTime.utc(2026, 5, 5));

      expect(result.messageId, await messageIdForSeq(env, tied, 0));
    });

    test('is a fast indexed query on a large conversation', () async {
      final big = await seedConversation(env, count: 30000, step: const Duration(minutes: 30), name: 'Big');

      final watch = Stopwatch()..start();
      final result = await navigation.lookup(big, DateTime.utc(2026, 6, 15));
      watch.stop();

      expect(result.kind, DateJumpKind.exact);
      expect(watch.elapsedMilliseconds, lessThan(500));
    });
  });

  group('ConversationController', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(env.db),
        privateStorageProvider.overrideWithValue(env.storage),
      ]);
    });
    tearDown(() => container.dispose());

    Future<ConversationController> open(int id) async {
      final provider = conversationControllerProvider(id);
      container.listen(provider, (_, __) {});
      await container.read(provider.future);
      return container.read(provider.notifier);
    }

    ConversationView view(int id) => container.read(conversationControllerProvider(id)).requireValue;

    test('jumpToMessage anchors the view on the message', () async {
      final controller = await open(chat);
      final target = await idOf(3);

      expect(await controller.jumpToMessage(target), isTrue);

      final v = view(chat);
      expect(v.anchored, isTrue);
      expect(v.anchorFraction, 0.25);
      expect(v.generation, 1);
      expect(v.rows[v.centerIndex].message.id, target);
      expect(v.rows.map((r) => r.message.seq), [0, 1, 2, 3, 4, 5]);
    });

    test('an unknown message leaves the view untouched', () async {
      final controller = await open(chat);
      final before = view(chat);

      expect(await controller.jumpToMessage(999999), isFalse);

      expect(identical(view(chat), before), isTrue);
    });

    test('a message from another conversation is rejected', () async {
      final other = await seedConversation(env, count: 3, name: 'Other');
      final controller = await open(chat);

      expect(await controller.jumpToMessage(await messageIdForSeq(env, other, 1)), isFalse);
    });

    test('jumpToDate navigates for exact and approximate dates', () async {
      final controller = await open(chat);

      final exact = await controller.jumpToDate(DateTime.utc(2026, 3, 3));
      expect(exact.kind, DateJumpKind.exact);
      expect(view(chat).rows[view(chat).centerIndex].message.seq, 3);

      final approximate = await controller.jumpToDate(DateTime.utc(2026, 3, 6));
      expect(approximate.kind, DateJumpKind.earlier);
      expect(view(chat).rows[view(chat).centerIndex].message.seq, 3);
      expect(view(chat).generation, 2);
    });

    test('jumpToDate does not navigate before the start of the chat', () async {
      final controller = await open(chat);
      final before = view(chat);

      final result = await controller.jumpToDate(DateTime.utc(2025, 1, 1));

      expect(result.kind, DateJumpKind.beforeStart);
      expect(identical(view(chat), before), isTrue);
    });

    test('jumping inside a large conversation loads only a window', () async {
      final big = await seedConversation(env, count: 5000, name: 'Big');
      final controller = await open(big);

      await controller.jumpToMessage(await messageIdForSeq(env, big, 2500));

      final v = view(big);
      expect(v.rows.length, lessThanOrEqualTo(141));
      expect(v.hasOlder, isTrue);
      expect(v.hasNewer, isTrue);
      expect(v.rows[v.centerIndex].message.seq, 2500);

      await controller.loadNewer();
      await controller.loadOlder();
      expect(view(big).rows[view(big).centerIndex].message.seq, 2500);
      expect(view(big).rows.length, lessThanOrEqualTo(241));
    });

    test('jumping to the latest message ends the newer side', () async {
      final big = await seedConversation(env, count: 400, name: 'Mid');
      final controller = await open(big);

      await controller.jumpToMessage(await messageIdForSeq(env, big, 399));

      expect(view(big).hasNewer, isFalse);
      expect(view(big).rows.last.message.seq, 399);
    });
  });
}
