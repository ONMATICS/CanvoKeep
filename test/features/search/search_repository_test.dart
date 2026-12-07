import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/message_repository.dart';
import 'package:chat_archive/data/repositories/search_repository.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:chat_archive/features/search/domain/search_models.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

ImportRow row(
  int seq,
  String body, {
  String sender = 'A',
  DateTime? at,
  MediaKind? media,
  MessageKind kind = MessageKind.text,
}) {
  return ImportRow(
    seq: seq,
    sentAt: at ?? DateTime.utc(2026, 3, 1).add(Duration(minutes: seq)),
    kind: media == null ? kind : MessageKind.media,
    body: body,
    sender: sender,
    media: media == null
        ? null
        : ImportMedia(
            originalFilename: 'file$seq',
            kind: media,
            availability: Availability.available,
            relativePath: 'chats/x/media/file$seq',
          ),
  );
}

void main() {
  late TestEnv env;
  late SearchRepository search;
  late int alpha;
  late int beta;

  setUp(() async {
    env = TestEnv.create();
    search = SearchRepository(env.db);

    alpha = await seedRows(
      env,
      (_) => [
        row(0, 'Hello world', at: DateTime.utc(2026, 3, 1, 9)),
        row(1, 'hello there café', sender: 'B', at: DateTime.utc(2026, 3, 2, 10)),
        row(2, 'Meeting tomorrow', at: DateTime.utc(2026, 3, 3, 11)),
        row(3, '😀 great job', sender: 'B', at: DateTime.utc(2026, 3, 4, 12)),
        row(4, 'Reunião amanhã', at: DateTime.utc(2026, 3, 5, 13)),
        row(5, 'سلام دوست', sender: 'B', at: DateTime.utc(2026, 3, 6, 14)),
        row(6, 'holiday photo', media: MediaKind.image, at: DateTime.utc(2026, 3, 7, 15)),
        row(7, '', sender: 'B', media: MediaKind.video, at: DateTime.utc(2026, 3, 8, 16)),
        row(8, 'report final', media: MediaKind.document, at: DateTime.utc(2026, 3, 9, 17)),
      ],
      name: 'Alpha',
    );
    beta = await seedRows(
      env,
      (_) => [
        row(0, 'hello from beta', sender: 'Zed', at: DateTime.utc(2026, 4, 1, 9)),
        row(1, 'another hello', sender: 'Zed', at: DateTime.utc(2026, 4, 2, 9)),
      ],
      name: 'Beta',
    );

    final hidden = await env.repo.createImporting(originalName: 'Hidden', fingerprint: 'hidden');
    await env.repo.insertBatch(hidden, [row(0, 'hello hidden import')]);
  });
  tearDown(() => env.dispose());

  Future<List<String>> bodies(String text, [SearchFilters filters = const SearchFilters()]) async {
    final page = await search.search(text, filters, limit: 100);
    return page.hits.map((h) => h.body).toList();
  }

  group('across conversations', () {
    test('finds matches in every completed conversation and ignores unfinished imports', () async {
      final page = await search.search('hello', const SearchFilters());

      expect(page.hits, hasLength(4));
      expect(page.hits.map((h) => h.conversationTitle).toSet(), {'Alpha', 'Beta'});
      expect(page.hits.any((h) => h.body.contains('hidden')), isFalse);
      expect(page.hasMore, isFalse);
    });

    test('returns sender, date and conversation for each hit', () async {
      final page = await search.search('beta', const SearchFilters());

      final hit = page.hits.single;
      expect(hit.conversationId, beta);
      expect(hit.conversationTitle, 'Beta');
      expect(hit.sender, 'Zed');
      expect(hit.sentAt, DateTime.utc(2026, 4, 1, 9));
    });

    test('orders hits newest first', () async {
      final page = await search.search('hello', const SearchFilters());

      final ids = page.hits.map((h) => h.messageId).toList();
      expect(ids, [...ids]..sort((a, b) => b.compareTo(a)));
    });
  });

  group('within one conversation', () {
    test('only returns that conversation', () async {
      final page = await search.search('hello', SearchFilters(conversationId: alpha));

      expect(page.hits, hasLength(2));
      expect(page.hits.every((h) => h.conversationId == alpha), isTrue);
    });
  });

  group('text matching', () {
    test('is case and diacritic insensitive', () async {
      expect(await bodies('CAFE'), ['hello there café']);
      expect(await bodies('reuniao'), ['Reunião amanhã']);
    });

    test('matches word prefixes as you type', () async {
      expect(await bodies('hel'), hasLength(4));
      expect(await bodies('mee'), ['Meeting tomorrow']);
    });

    test('requires every term', () async {
      expect(await bodies('hello world'), ['Hello world']);
      expect(await bodies('hello zebra'), isEmpty);
    });

    test('supports exact phrases', () async {
      expect(await bodies('"hello there"'), ['hello there café']);
      expect(await bodies('"there hello"'), isEmpty);
    });

    test('searches non-Latin scripts', () async {
      expect(await bodies('سلام'), ['سلام دوست']);
      expect(await bodies('سل'), ['سلام دوست']);
    });

    test('finds emoji even though the tokenizer ignores them', () async {
      expect(await bodies('😀'), ['😀 great job']);
      expect(await bodies('😀 great'), ['😀 great job']);
      expect(await bodies('😀 meeting'), isEmpty);
    });

    test('returns an empty page when nothing matches', () async {
      final page = await search.search('qwertyuiop', const SearchFilters());

      expect(page.hits, isEmpty);
      expect(page.hasMore, isFalse);
      expect(page.nextCursor, isNull);
    });

    test('blank input without filters returns nothing', () async {
      expect((await search.search('  ', const SearchFilters())).hits, isEmpty);
    });

    test('operator characters never break the query', () async {
      for (final input in ['AND', 'OR', 'NOT', 'NEAR(', '"', '*', '-', '(', 'a:b', 'hello"', '^^']) {
        await expectLater(search.search(input, const SearchFilters()), completes, reason: input);
      }
    });
  });

  group('filters', () {
    test('sender', () async {
      final page = await search.search('hello', SearchFilters(conversationId: alpha, sender: 'B'));

      expect(page.hits.map((h) => h.body), ['hello there café']);
    });

    test('date range is inclusive of both days', () async {
      final filters = SearchFilters(
        conversationId: alpha,
        from: DateTime.utc(2026, 3, 2),
        to: DateTime.utc(2026, 3, 4),
      );

      final page = await search.search('', filters, limit: 100);

      expect(page.hits.map((h) => h.body), ['😀 great job', 'Meeting tomorrow', 'hello there café']);
    });

    test('open-ended date ranges', () async {
      final after = await search.search('', SearchFilters(conversationId: alpha, from: DateTime.utc(2026, 3, 8)));
      final before = await search.search('', SearchFilters(conversationId: alpha, to: DateTime.utc(2026, 3, 1)));

      expect(after.hits, hasLength(2));
      expect(before.hits.map((h) => h.body), ['Hello world']);
    });

    test('attachment types', () async {
      Future<int> count(AttachmentFilter f) async =>
          (await search.search('', SearchFilters(conversationId: alpha, attachment: f))).hits.length;

      expect(await count(AttachmentFilter.any), 3);
      expect(await count(AttachmentFilter.image), 1);
      expect(await count(AttachmentFilter.video), 1);
      expect(await count(AttachmentFilter.document), 1);
      expect(await count(AttachmentFilter.audio), 0);
    });

    test('filters combine with the text query', () async {
      final filters = SearchFilters(
        conversationId: alpha,
        sender: 'A',
        from: DateTime.utc(2026, 3, 1),
        to: DateTime.utc(2026, 3, 9),
        attachment: AttachmentFilter.image,
      );

      expect((await search.search('holiday', filters)).hits, hasLength(1));
      expect((await search.search('report', filters)).hits, isEmpty);
    });

    test('a filter-only search can browse without text', () async {
      final page = await search.search('', SearchFilters(conversationId: alpha, sender: 'B'));

      expect(page.hits, hasLength(4));
    });

    test('conversation plus emoji literal', () async {
      final page = await search.search('😀', SearchFilters(conversationId: beta));

      expect(page.hits, isEmpty);
    });
  });

  group('pagination', () {
    test('walks a large result set with a keyset and no duplicates', () async {
      final big = await seedRows(
        env,
        (_) => [for (var i = 0; i < 250; i++) row(i, i.isEven ? 'needle $i' : 'hay $i')],
        name: 'Big',
      );
      final filters = SearchFilters(conversationId: big);

      final ids = <int>[];
      var pages = 0;
      int? cursor;
      while (true) {
        final page = await search.search('needle', filters, beforeId: cursor, limit: 30);
        ids.addAll(page.hits.map((h) => h.messageId));
        pages++;
        if (!page.hasMore) break;
        cursor = page.nextCursor;
      }

      expect(ids, hasLength(125));
      expect(ids.toSet(), hasLength(125));
      expect(ids, [...ids]..sort((a, b) => b.compareTo(a)));
      expect(pages, 5);
    });

    test('filter-only pagination also uses a keyset', () async {
      final big = await seedRows(env, (_) => [for (var i = 0; i < 95; i++) row(i, 'm$i')], name: 'Big');
      final filters = SearchFilters(conversationId: big);

      final first = await search.search('', filters, limit: 40);
      final second = await search.search('', filters, beforeId: first.nextCursor, limit: 40);
      final third = await search.search('', filters, beforeId: second.nextCursor, limit: 40);

      expect([first.hits.length, second.hits.length, third.hits.length], [40, 40, 15]);
      expect(third.hasMore, isFalse);
    });

    test('a large corpus returns the first page quickly through the FTS index', () async {
      final big = await seedRows(
        env,
        (_) => [for (var i = 0; i < 20000; i++) row(i, i % 50 == 0 ? 'rareword $i' : 'common text $i')],
        name: 'Huge',
      );

      final watch = Stopwatch()..start();
      final page = await search.search('rareword', SearchFilters(conversationId: big), limit: 30);
      watch.stop();

      expect(page.hits, hasLength(30));
      expect(page.hasMore, isTrue);
      expect(watch.elapsedMilliseconds, lessThan(1500));

      final plan = await env.db.customSelect(
        'EXPLAIN QUERY PLAN SELECT m.id FROM messages_fts JOIN messages m ON m.id = messages_fts.rowid '
        'WHERE messages_fts MATCH ? AND messages_fts.rowid < ? ORDER BY messages_fts.rowid DESC LIMIT 31',
        variables: [const Variable<String>('"rareword"*'), const Variable<int>(1 << 40)],
      ).get();
      final detail = plan.map((r) => r.read<String>('detail')).join(' ');
      expect(detail, contains('VIRTUAL TABLE INDEX'));
    });
  });

  group('navigating to a match', () {
    test('a hit resolves to the right message window', () async {
      final hit = (await search.search('holiday', SearchFilters(conversationId: alpha))).hits.single;

      final window = await MessageRepository(env.db).windowAround(hit.conversationId, hit.messageId);

      expect(window!.anchor.id, hit.messageId);
      expect(window.anchor.body, 'holiday photo');
      expect(window.older.items.last.body, 'سلام دوست');
      expect(window.newer.items.first.sender, 'B');
    });
  });
}
