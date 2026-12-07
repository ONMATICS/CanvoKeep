import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/media_gallery_repository.dart';
import 'package:chat_archive/features/gallery/application/gallery_controller.dart';
import 'package:chat_archive/features/gallery/domain/gallery_models.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/phase7_fakes.dart';
import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late MediaGalleryRepository gallery;
  late int chat;
  late int other;

  setUp(() async {
    env = TestEnv.create();
    gallery = MediaGalleryRepository(env.db);

    chat = await seedRows(
      env,
      (_) => [
        mediaRow(0, 'a.jpg', MediaKind.image),
        mediaRow(1, 'b.png', MediaKind.image),
        mediaRow(2, 'clip.mp4', MediaKind.video),
        mediaRow(3, 'PTT-1.opus', MediaKind.audio),
        mediaRow(4, 'song.mp3', MediaKind.audio),
        mediaRow(5, 'report.pdf', MediaKind.document),
        mediaRow(6, 'sheet.xlsx', MediaKind.document),
        mediaRow(7, 'card.vcf', MediaKind.contact),
        mediaRow(8, 'archive.zip', MediaKind.other),
        mediaRow(
          9,
          'gone.jpg',
          MediaKind.image,
          availability: Availability.missing,
        ),
        mediaRow(10, '', MediaKind.other, availability: Availability.omitted),
        ImportRow(
          seq: 11,
          sentAt: DateTime.utc(2026, 3, 1, 1),
          kind: MessageKind.text,
          body: 'just text',
          sender: 'A',
        ),
      ],
      name: 'Chat',
    );
    other = await seedRows(
      env,
      (_) => [mediaRow(0, 'elsewhere.jpg', MediaKind.image)],
      name: 'Other',
    );
  });
  tearDown(() => env.dispose());

  Future<List<String>> names(GalleryCategory category) async =>
      (await gallery.page(
        chat,
        category,
      )).items.map((i) => i.filename).toList();

  group('filtering', () {
    test('each category lists only its own media, newest first', () async {
      expect(await names(GalleryCategory.photos), ['b.png', 'a.jpg']);
      expect(await names(GalleryCategory.videos), ['clip.mp4']);
      expect(await names(GalleryCategory.audio), ['song.mp3', 'PTT-1.opus']);
      expect(await names(GalleryCategory.documents), [
        'sheet.xlsx',
        'report.pdf',
      ]);
      expect(await names(GalleryCategory.other), ['archive.zip', 'card.vcf']);
    });

    test('missing and omitted attachments are not listed', () async {
      final all = [for (final c in GalleryCategory.values) ...await names(c)];

      expect(all, isNot(contains('gone.jpg')));
      expect(all.where((n) => n.isEmpty), isEmpty);
      expect(all, hasLength(9));
    });

    test('only the requested conversation is searched', () async {
      final result = await gallery.page(other, GalleryCategory.photos);

      expect(result.items.map((i) => i.filename), ['elsewhere.jpg']);
      expect(result.items.single.conversationId, other);
    });

    test('items carry the data the gallery needs', () async {
      final item = (await gallery.page(
        chat,
        GalleryCategory.documents,
      )).items.last;

      expect(item.filename, 'report.pdf');
      expect(item.kind, MediaKind.document);
      expect(item.localPath, 'chats/x/media/report.pdf');
      expect(item.sizeBytes, 10);
      expect(item.sender, 'A');
      expect(item.sentAt, DateTime.utc(2026, 3, 1, 0, 5));
      expect(item.toAttachment().availability, Availability.available);
    });

    test('counts per category match the listings', () async {
      final counts = await gallery.counts(chat);

      expect(counts[GalleryCategory.photos], 2);
      expect(counts[GalleryCategory.videos], 1);
      expect(counts[GalleryCategory.audio], 2);
      expect(counts[GalleryCategory.documents], 2);
      expect(counts[GalleryCategory.other], 2);
      for (final category in GalleryCategory.values) {
        expect(
          counts[category],
          (await names(category)).length,
          reason: category.name,
        );
      }
    });

    test('an empty conversation has empty categories', () async {
      final empty = await seedConversation(env, count: 3, name: 'Empty');

      expect((await gallery.counts(empty)).values.every((n) => n == 0), isTrue);
      expect(
        (await gallery.page(empty, GalleryCategory.photos)).items,
        isEmpty,
      );
    });

    test('media kinds map to the expected categories', () {
      expect(GalleryCategory.of(MediaKind.image), GalleryCategory.photos);
      expect(GalleryCategory.of(MediaKind.contact), GalleryCategory.other);
      expect(GalleryCategory.of(MediaKind.audio), GalleryCategory.audio);
      expect(GalleryCategory.byName('videos'), GalleryCategory.videos);
      expect(GalleryCategory.byName('nope'), isNull);
    });
  });

  group('pagination', () {
    test('walks a large category with a keyset and no duplicates', () async {
      final big = await seedRows(
        env,
        (_) => [
          for (var i = 0; i < 150; i++)
            mediaRow(i * 2, 'p$i.jpg', MediaKind.image),
          for (var i = 0; i < 30; i++)
            mediaRow(i * 2 + 1, 'v$i.mp4', MediaKind.video),
        ]..sort((a, b) => a.seq.compareTo(b.seq)),
        name: 'Big',
      );

      final collected = <int>[];
      GalleryCursor? cursor;
      var pages = 0;
      while (true) {
        final page = await gallery.page(
          big,
          GalleryCategory.photos,
          before: cursor,
          limit: 60,
        );
        collected.addAll(page.items.map((i) => i.attachmentId));
        pages++;
        if (!page.hasMore) break;
        cursor = page.cursor;
      }

      expect(collected, hasLength(150));
      expect(collected.toSet(), hasLength(150));
      expect(pages, 3);
      expect(collected, [...collected]..sort((a, b) => b.compareTo(a)));
    });

    test(
      'a very large conversation returns a page without scanning it all',
      () async {
        final huge = await seedRows(
          env,
          (_) => [
            for (var i = 0; i < 20000; i++)
              i % 20 == 0
                  ? mediaRow(i, 'p$i.jpg', MediaKind.image)
                  : ImportRow(
                      seq: i,
                      sentAt: DateTime.utc(
                        2026,
                        1,
                        1,
                      ).add(Duration(minutes: i)),
                      kind: MessageKind.text,
                      body: 't$i',
                      sender: 'A',
                    ),
          ],
          name: 'Huge',
        );

        final watch = Stopwatch()..start();
        final page = await gallery.page(
          huge,
          GalleryCategory.photos,
          limit: 60,
        );
        watch.stop();

        expect(page.items, hasLength(60));
        expect(page.hasMore, isTrue);
        expect(watch.elapsedMilliseconds, lessThan(1000));
      },
    );
  });

  group('GalleryController', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(env.db)],
      );
    });
    tearDown(() => container.dispose());

    test('loads the first page and then more on demand', () async {
      final big = await seedRows(
        env,
        (_) => [
          for (var i = 0; i < 130; i++) mediaRow(i, 'p$i.jpg', MediaKind.image),
        ],
        name: 'Big',
      );
      final key = (conversationId: big, category: GalleryCategory.photos);
      container.listen(galleryControllerProvider(key), (_, __) {});

      final first = await container.read(galleryControllerProvider(key).future);
      expect(first.items, hasLength(60));
      expect(first.hasMore, isTrue);

      final notifier = container.read(galleryControllerProvider(key).notifier);
      await notifier.loadMore();
      await notifier.loadMore();
      await notifier.loadMore();

      final state = container.read(galleryControllerProvider(key)).requireValue;
      expect(state.items, hasLength(130));
      expect(state.items.map((i) => i.attachmentId).toSet(), hasLength(130));
      expect(state.hasMore, isFalse);
    });

    test('counts are exposed per conversation', () async {
      container.listen(galleryCountsProvider(chat), (_, __) {});

      final counts = await container.read(galleryCountsProvider(chat).future);

      expect(counts[GalleryCategory.photos], 2);
    });

    test('a failed page can be retried without losing loaded items', () async {
      final repository = _RetryGalleryRepository();
      final retryContainer = ProviderContainer(
        overrides: [
          mediaGalleryRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(retryContainer.dispose);
      const key = (conversationId: 1, category: GalleryCategory.photos);
      retryContainer.listen(galleryControllerProvider(key), (_, __) {});

      await retryContainer.read(galleryControllerProvider(key).future);
      final notifier = retryContainer.read(
        galleryControllerProvider(key).notifier,
      );
      await notifier.loadMore();

      final failed = retryContainer
          .read(galleryControllerProvider(key))
          .requireValue;
      expect(failed.loadingMoreFailed, isTrue);
      expect(failed.items, hasLength(1));

      await notifier.loadMore();

      final retried = retryContainer
          .read(galleryControllerProvider(key))
          .requireValue;
      expect(retried.loadingMoreFailed, isFalse);
      expect(retried.items, hasLength(2));
    });
  });
}

class _RetryGalleryRepository implements MediaGalleryRepository {
  var _failNextPage = true;

  @override
  Future<GalleryPage> page(
    int conversationId,
    GalleryCategory category, {
    GalleryCursor? before,
    int limit = 60,
  }) async {
    if (before == null) {
      return GalleryPage(
        items: [_item(conversationId, 1)],
        hasMore: true,
        cursor: const GalleryCursor(1, 1),
      );
    }
    if (_failNextPage) {
      _failNextPage = false;
      throw StateError('page load failed');
    }
    return GalleryPage(
      items: [_item(conversationId, 2)],
      hasMore: false,
      cursor: const GalleryCursor(2, 2),
    );
  }

  @override
  Future<Map<GalleryCategory, int>> counts(int conversationId) async => {};

  GalleryItem _item(int conversationId, int id) => GalleryItem(
    attachmentId: id,
    messageId: id,
    conversationId: conversationId,
    seq: id,
    filename: '$id.jpg',
    kind: MediaKind.image,
    sentAt: DateTime.utc(2026, 1, id),
  );
}
