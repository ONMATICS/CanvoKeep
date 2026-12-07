import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/repositories/reading_position_repository.dart';
import 'package:chat_archive/features/conversation/application/conversation_controller.dart';
import 'package:chat_archive/features/conversation/application/conversation_view.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late ProviderContainer container;
  late ReadingPositionRepository positions;

  setUp(() {
    env = TestEnv.create();
    positions = ReadingPositionRepository(env.db);
    container = ProviderContainer(overrides: [
      privateStorageProvider.overrideWithValue(env.storage),
      appDatabaseProvider.overrideWithValue(env.db),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await env.dispose();
  });

  Future<ConversationView> open(int id) async {
    final provider = conversationControllerProvider(id);
    container.listen(provider, (_, __) {});
    return container.read(provider.future);
  }

  ConversationView current(int id) =>
      container.read(conversationControllerProvider(id)).requireValue;

  List<int> seqs(ConversationView v) => v.rows.map((r) => r.message.seq).toList();

  test('first opening starts at the latest messages', () async {
    final id = await seedConversation(env, count: 300);

    final view = await open(id);

    expect(view.anchored, isFalse);
    expect(view.rows, hasLength(50));
    expect(view.rows.last.message.seq, 299);
    expect(view.centerIndex, view.rows.length);
    expect(view.hasOlder, isTrue);
    expect(view.hasNewer, isFalse);
  });

  test('an empty conversation yields an empty view', () async {
    final id = await seedConversation(env, count: 0);

    final view = await open(id);

    expect(view.rows, isEmpty);
    expect(view.hasOlder, isFalse);
    expect(view.hasNewer, isFalse);
  });

  test('a large conversation loads only the first page', () async {
    final id = await seedConversation(env, count: 20000);

    final view = await open(id);

    expect(view.rows, hasLength(50));
    expect(view.hasOlder, isTrue);
  });

  test('loadOlder prepends pages until the start without duplicates', () async {
    final id = await seedConversation(env, count: 130);
    await open(id);
    final controller = container.read(conversationControllerProvider(id).notifier);

    await controller.loadOlder();
    expect(current(id).rows, hasLength(100));
    expect(current(id).centerIndex, 100);

    await controller.loadOlder();
    await controller.loadOlder();

    final view = current(id);
    expect(view.hasOlder, isFalse);
    expect(seqs(view), [for (var i = 0; i < 130; i++) i]);
    expect(view.rows.first.showDate, isTrue);
  });

  test('date and group flags are recomputed across page boundaries', () async {
    final id = await seedConversation(env, count: 130, step: const Duration(hours: 5));
    await open(id);
    final controller = container.read(conversationControllerProvider(id).notifier);

    await controller.loadOlder();
    await controller.loadOlder();
    await controller.loadOlder();

    final rows = current(id).rows;
    for (var i = 1; i < rows.length; i++) {
      final a = rows[i - 1].message.sentAt;
      final b = rows[i].message.sentAt;
      final sameDay = a.year == b.year && a.month == b.month && a.day == b.day;
      expect(rows[i].showDate, !sameDay, reason: 'row $i');
    }
  });

  test('restores the saved reading position and can page both ways', () async {
    final id = await seedConversation(env, count: 300);
    await positions.save(id, await messageIdForSeq(env, id, 100));

    final view = await open(id);

    expect(view.anchored, isTrue);
    expect(view.rows[view.centerIndex].message.seq, 100);
    expect(view.hasOlder, isTrue);
    expect(view.hasNewer, isTrue);

    final controller = container.read(conversationControllerProvider(id).notifier);
    await controller.loadNewer();
    await controller.loadOlder();

    final after = current(id);
    expect(after.rows[after.centerIndex].message.seq, 100);
    expect(after.rows.last.message.seq, 100 + 100 + 50);
    expect(after.rows.first.message.seq, 100 - 40 - 50);
  });

  test('a saved position near the end opens at the latest messages', () async {
    final id = await seedConversation(env, count: 300);
    await positions.save(id, await messageIdForSeq(env, id, 280));

    final view = await open(id);

    expect(view.anchored, isFalse);
    expect(view.rows.last.message.seq, 299);
  });

  test('a deleted reading-position message falls back to the latest messages', () async {
    final id = await seedConversation(env, count: 300);
    final messageId = await messageIdForSeq(env, id, 100);
    await positions.save(id, messageId);

    await (env.db.delete(env.db.messages)..where((m) => m.id.equals(messageId))).go();

    expect(await positions.lastReadMessageId(id), isNull);
    final view = await open(id);
    expect(view.anchored, isFalse);
    expect(view.rows.last.message.seq, 299);
  });

  test('a position pointing at another conversation is ignored', () async {
    final a = await seedConversation(env, count: 200, name: 'A');
    final b = await seedConversation(env, count: 200, name: 'B');
    await positions.save(a, await messageIdForSeq(env, b, 50));

    final view = await open(a);

    expect(view.anchored, isFalse);
    expect(view.rows.last.message.conversationId, a);
  });

  test('jumpToLatest leaves an anchored view and bumps the generation', () async {
    final id = await seedConversation(env, count: 300);
    await positions.save(id, await messageIdForSeq(env, id, 100));
    await open(id);

    await container.read(conversationControllerProvider(id).notifier).jumpToLatest();

    final view = current(id);
    expect(view.anchored, isFalse);
    expect(view.generation, 1);
    expect(view.rows.last.message.seq, 299);
  });
}
