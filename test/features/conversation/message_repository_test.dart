import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/message_repository.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';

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

  List<int> seqs(Iterable<ChatMessage> items) => items.map((m) => m.seq).toList();

  test('latest returns the newest page in ascending order', () async {
    final id = await seedConversation(env, count: 175);

    final page = await messages.latest(id, limit: 50);

    expect(seqs(page.items), [for (var i = 125; i < 175; i++) i]);
    expect(page.hasMore, isTrue);
    expect(page.boundary?.seq, 124);
  });

  test('walks backwards through the whole conversation without gaps or duplicates', () async {
    final id = await seedConversation(env, count: 175);

    var page = await messages.latest(id, limit: 50);
    final collected = [...page.items];
    var pages = 1;
    while (page.hasMore) {
      page = await messages.pageBefore(id, collected.first.cursor, limit: 50);
      collected.insertAll(0, page.items);
      pages++;
    }

    expect(pages, 4);
    expect(seqs(collected), [for (var i = 0; i < 175; i++) i]);
    expect(page.items.length, 25);
  });

  test('walks forwards from the middle', () async {
    final id = await seedConversation(env, count: 120);
    final start = await messages.byId(id, await messageIdForSeq(env, id, 10));

    var page = await messages.pageAfter(id, start!.cursor, limit: 50);
    final collected = [...page.items];
    while (page.hasMore) {
      page = await messages.pageAfter(id, collected.last.cursor, limit: 50);
      collected.addAll(page.items);
    }

    expect(seqs(collected), [for (var i = 11; i < 120; i++) i]);
  });

  test('equal timestamps are ordered by sequence and pages never skip or repeat', () async {
    final sameTime = DateTime.utc(2026, 3, 1, 12);
    final id = await seedRows(
      env,
      (_) => [
        for (var i = 0; i < 40; i++)
          ImportRow(seq: i, sentAt: sameTime, kind: MessageKind.text, body: 'm$i', sender: 'A'),
      ],
    );

    var page = await messages.latest(id, limit: 7);
    final collected = [...page.items];
    while (page.hasMore) {
      page = await messages.pageBefore(id, collected.first.cursor, limit: 7);
      collected.insertAll(0, page.items);
    }

    expect(seqs(collected), [for (var i = 0; i < 40; i++) i]);
  });

  test('orders by timestamp before sequence', () async {
    final id = await seedRows(
      env,
      (_) => [
        ImportRow(seq: 0, sentAt: DateTime.utc(2026, 3, 1, 10), kind: MessageKind.text, body: 'late', sender: 'A'),
        ImportRow(seq: 1, sentAt: DateTime.utc(2026, 3, 1, 9, 59), kind: MessageKind.text, body: 'early', sender: 'A'),
      ],
    );

    final page = await messages.latest(id);

    expect(page.items.map((m) => m.body), ['early', 'late']);
  });

  test('a conversation with no messages returns an empty page', () async {
    final id = await seedConversation(env, count: 0);

    final page = await messages.latest(id);

    expect(page.items, isEmpty);
    expect(page.hasMore, isFalse);
    expect(page.boundary, isNull);
  });

  test('windowAround returns neighbours on both sides', () async {
    final id = await seedConversation(env, count: 300);
    final anchorId = await messageIdForSeq(env, id, 150);

    final window = await messages.windowAround(id, anchorId, before: 40, after: 100);

    expect(window!.anchor.seq, 150);
    expect(seqs(window.older.items), [for (var i = 110; i < 150; i++) i]);
    expect(window.older.hasMore, isTrue);
    expect(seqs(window.newer.items), [for (var i = 151; i < 251; i++) i]);
    expect(window.newer.hasMore, isTrue);
  });

  test('windowAround is null for an unknown or foreign message', () async {
    final a = await seedConversation(env, count: 5, name: 'A');
    final b = await seedConversation(env, count: 5, name: 'B');
    final foreign = await messageIdForSeq(env, b, 2);

    expect(await messages.windowAround(a, 999999), isNull);
    expect(await messages.windowAround(a, foreign), isNull);
  });

  test('maps available, missing and omitted attachments', () async {
    final id = await seedRows(env, (cid) {
      final base = DateTime.utc(2026, 3, 1);
      return [
        ImportRow(
          seq: 0,
          sentAt: base,
          kind: MessageKind.media,
          body: '',
          sender: 'A',
          media: ImportMedia(
            originalFilename: 'a.jpg',
            kind: MediaKind.image,
            availability: Availability.available,
            relativePath: 'chats/$cid/media/a.jpg',
            sizeBytes: 12,
          ),
        ),
        ImportRow(
          seq: 1,
          sentAt: base.add(const Duration(minutes: 1)),
          kind: MessageKind.media,
          body: '',
          sender: 'A',
          media: const ImportMedia(
            originalFilename: 'b.opus',
            kind: MediaKind.audio,
            availability: Availability.missing,
          ),
        ),
        ImportRow(
          seq: 2,
          sentAt: base.add(const Duration(minutes: 2)),
          kind: MessageKind.media,
          body: '',
          sender: 'A',
          media: const ImportMedia(
            originalFilename: '',
            kind: MediaKind.other,
            availability: Availability.omitted,
          ),
        ),
        ImportRow(
          seq: 3,
          sentAt: base.add(const Duration(minutes: 3)),
          kind: MessageKind.text,
          body: 'plain',
          sender: 'A',
        ),
      ];
    });

    final items = (await messages.latest(id)).items;

    expect(items[0].attachment!.availability, Availability.available);
    expect(items[0].attachment!.localPath, 'chats/$id/media/a.jpg');
    expect(items[0].attachment!.sizeBytes, 12);
    expect(items[1].attachment!.availability, Availability.missing);
    expect(items[1].attachment!.localPath, isNull);
    expect(items[2].attachment!.availability, Availability.omitted);
    expect(items[3].attachment, isNull);
  });

  test('a large conversation is read one page at a time using an index', () async {
    final id = await seedConversation(env, count: 20000);

    final watch = Stopwatch()..start();
    final page = await messages.latest(id, limit: 50);
    final older = await messages.pageBefore(id, page.items.first.cursor, limit: 50);
    watch.stop();

    expect(page.items, hasLength(50));
    expect(older.items, hasLength(50));
    expect(older.items.last.seq, 19949);
    expect(watch.elapsedMilliseconds, lessThan(1000));

    final plan = await env.db.customSelect(
      'EXPLAIN QUERY PLAN SELECT seq FROM messages WHERE conversation_id = ? '
      'AND sent_at <= ? AND (sent_at < ? OR seq < ?) ORDER BY sent_at DESC, seq DESC LIMIT 51',
      variables: [
        Variable<int>(id),
        const Variable<int>(1),
        const Variable<int>(1),
        const Variable<int>(1),
      ],
    ).get();
    final detail = plan.map((r) => r.read<String>('detail')).join(' ');
    expect(detail, contains('INDEX'));
    expect(detail, isNot(contains('USE TEMP B-TREE')));
  });
}
