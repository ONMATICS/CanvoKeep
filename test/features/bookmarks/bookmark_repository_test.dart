import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/bookmark_repository.dart';
import 'package:chat_archive/data/repositories/message_repository.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late BookmarkRepository bookmarks;
  late int chat;
  late int other;

  Future<int> idOf(int conversation, int seq) => messageIdForSeq(env, conversation, seq);

  setUp(() async {
    env = TestEnv.create();
    bookmarks = BookmarkRepository(env.db);
    chat = await seedRows(
      env,
      (_) => [
        for (var i = 0; i < 6; i++)
          ImportRow(
            seq: i,
            sentAt: DateTime.utc(2026, 3, 1, 9, i),
            kind: MessageKind.text,
            body: i == 3 ? '100% sure_thing' : 'message $i',
            sender: i.isEven ? 'Sam' : 'Lee',
          ),
      ],
      name: 'Family',
    );
    other = await seedRows(
      env,
      (_) => [
        ImportRow(
          seq: 0,
          sentAt: DateTime.utc(2026, 3, 2),
          kind: MessageKind.text,
          body: 'work update',
          sender: 'Boss',
        ),
      ],
      name: 'Work',
    );
  });
  tearDown(() => env.dispose());

  test('creates a bookmark for the message and derives its conversation', () async {
    final id = await idOf(chat, 2);

    expect(await bookmarks.add(id), isTrue);

    final row = await env.db.select(env.db.bookmarks).getSingle();
    expect(row.messageId, id);
    expect(row.conversationId, chat);
    expect(row.note, isNull);
  });

  test('prevents duplicate bookmarks for the same message', () async {
    final id = await idOf(chat, 2);

    expect(await bookmarks.add(id, note: 'first'), isTrue);
    expect(await bookmarks.add(id, note: 'second'), isFalse);

    final rows = await env.db.select(env.db.bookmarks).get();
    expect(rows, hasLength(1));
    expect(rows.single.note, 'first');
  });

  test('refuses an unknown message', () async {
    expect(await bookmarks.add(999999), isFalse);
    expect(await env.db.select(env.db.bookmarks).get(), isEmpty);
  });

  test('removes a bookmark and reports whether anything was removed', () async {
    final id = await idOf(chat, 1);
    await bookmarks.add(id);

    expect(await bookmarks.remove(id), isTrue);
    expect(await bookmarks.remove(id), isFalse);
    expect(await bookmarks.find(id), isNull);
  });

  test('a removed bookmark can be created again', () async {
    final id = await idOf(chat, 1);
    await bookmarks.add(id, note: 'x');
    await bookmarks.remove(id);

    expect(await bookmarks.add(id, note: 'again'), isTrue);
    expect((await bookmarks.find(id))!.note, 'again');
  });

  group('notes', () {
    test('can be added, edited and cleared', () async {
      final id = await idOf(chat, 0);
      await bookmarks.add(id);

      expect(await bookmarks.setNote(id, '  remember this  '), isTrue);
      expect((await bookmarks.find(id))!.note, 'remember this');

      await bookmarks.setNote(id, 'updated');
      expect((await bookmarks.find(id))!.note, 'updated');

      await bookmarks.setNote(id, '   ');
      expect((await bookmarks.find(id))!.note, isNull);
    });

    test('are limited to a short length', () async {
      final id = await idOf(chat, 0);

      await bookmarks.add(id, note: 'x' * 500);

      expect((await bookmarks.find(id))!.note!.length, maxBookmarkNoteLength);
    });

    test('cannot be set on a message that is not bookmarked', () async {
      expect(await bookmarks.setNote(await idOf(chat, 0), 'nope'), isFalse);
    });
  });

  group('watching', () {
    test('watchIds follows additions and removals for one conversation', () async {
      final id = await idOf(chat, 4);
      final elsewhere = await idOf(other, 0);
      final emitted = <Set<int>>[];
      final sub = bookmarks.watchIds(chat).listen(emitted.add);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      await bookmarks.add(id);
      await bookmarks.add(elsewhere);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await bookmarks.remove(id);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();

      expect(emitted.first, isEmpty);
      expect(emitted.any((s) => s.contains(id)), isTrue);
      expect(emitted.every((s) => !s.contains(elsewhere)), isTrue);
      expect(emitted.last, isEmpty);
    });
  });

  group('listing', () {
    setUp(() async {
      await bookmarks.add(await idOf(chat, 0), note: 'first');
      await bookmarks.add(await idOf(chat, 3));
      await bookmarks.add(await idOf(other, 0), note: 'follow up');
    });

    test('returns real records newest bookmark first with conversation, sender, date and note', () async {
      final items = await bookmarks.watchList().first;

      expect(items.map((i) => i.conversationTitle), ['Work', 'Family', 'Family']);
      expect(items.first.sender, 'Boss');
      expect(items.first.note, 'follow up');
      expect(items.first.preview, 'work update');
      expect(items.first.sentAt, DateTime.utc(2026, 3, 2));
      expect(items.last.note, 'first');
      expect(items[1].note, isNull);
    });

    test('can be limited to one conversation', () async {
      final items = await bookmarks.watchList(conversationId: chat).first;

      expect(items, hasLength(2));
      expect(items.every((i) => i.conversationId == chat), isTrue);
    });

    test('filters by note, message text, sender and conversation name', () async {
      Future<int> count(String q) async => (await bookmarks.watchList(query: q).first).length;

      expect(await count('follow'), 1);
      expect(await count('message 0'), 1);
      expect(await count('boss'), 1);
      expect(await count('family'), 2);
      expect(await count('nothing like this'), 0);
    });

    test('treats % and _ in the query literally', () async {
      expect((await bookmarks.watchList(query: '100%').first), hasLength(1));
      expect((await bookmarks.watchList(query: 'sure_thing').first), hasLength(1));
      expect((await bookmarks.watchList(query: '%').first), hasLength(1));
      expect((await bookmarks.watchList(query: '_').first), hasLength(1));
    });

    test('respects the limit', () async {
      expect(await bookmarks.watchList(limit: 2).first, hasLength(2));
    });

    test('updates when a bookmark is added', () async {
      final emitted = <int>[];
      final sub = bookmarks.watchList().listen((items) => emitted.add(items.length));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await bookmarks.add(await idOf(chat, 5));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();

      expect(emitted.first, 3);
      expect(emitted.last, 4);
    });
  });

  group('lifecycle', () {
    test('deleting a message removes its bookmark', () async {
      final id = await idOf(chat, 2);
      await bookmarks.add(id);

      await (env.db.delete(env.db.messages)..where((m) => m.id.equals(id))).go();

      expect(await env.db.select(env.db.bookmarks).get(), isEmpty);
    });

    test('deleting a conversation removes its bookmarks', () async {
      await bookmarks.add(await idOf(chat, 2));
      await bookmarks.add(await idOf(other, 0));

      await env.repo.deleteConversation(chat);

      final rows = await env.db.select(env.db.bookmarks).get();
      expect(rows.single.conversationId, other);
    });
  });

  test('opening a bookmark resolves to its original message', () async {
    final id = await idOf(chat, 4);
    await bookmarks.add(id, note: 'jump here');

    final item = (await bookmarks.watchList(conversationId: chat).first).single;
    final window = await MessageRepository(env.db).windowAround(item.conversationId, item.messageId);

    expect(window!.anchor.id, id);
    expect(window.anchor.body, 'message 4');
    expect(window.older.items.last.body, '100% sure_thing');
    expect(window.newer.items.single.body, 'message 5');
  });
}
