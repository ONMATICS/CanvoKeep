import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/bookmark_repository.dart';
import 'package:chat_archive/data/repositories/conversation_details_repository.dart';
import 'package:chat_archive/data/repositories/conversation_stats_repository.dart';
import 'package:chat_archive/data/repositories/media_gallery_repository.dart';
import 'package:chat_archive/features/gallery/domain/gallery_models.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/phase7_fakes.dart';
import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late ConversationStatsRepository stats;
  late int chat;

  setUp(() async {
    env = TestEnv.create();
    stats = ConversationStatsRepository(env.db);
    chat = await seedRows(
      env,
      (_) => [
        mediaRow(0, 'a.jpg', MediaKind.image, at: DateTime.utc(2026, 2, 1, 8)),
        mediaRow(1, 'b.jpg', MediaKind.image),
        mediaRow(2, 'c.mp4', MediaKind.video),
        mediaRow(3, 'd.opus', MediaKind.audio),
        mediaRow(4, 'e.pdf', MediaKind.document),
        mediaRow(5, 'f.vcf', MediaKind.contact),
        mediaRow(
          6,
          'x.jpg',
          MediaKind.image,
          availability: Availability.missing,
        ),
        mediaRow(
          7,
          'y.mp4',
          MediaKind.video,
          availability: Availability.missing,
        ),
        mediaRow(8, '', MediaKind.other, availability: Availability.omitted),
        ImportRow(
          seq: 9,
          sentAt: DateTime.utc(2026, 3, 5, 18, 30),
          kind: MessageKind.text,
          body: 'hello',
          sender: 'B',
        ),
      ],
      name: 'Family',
    );
  });
  tearDown(() => env.dispose());

  test('counts available media per category', () async {
    final s = await stats.load(chat);

    expect(s.mediaCounts[GalleryCategory.photos], 2);
    expect(s.mediaCounts[GalleryCategory.videos], 1);
    expect(s.mediaCounts[GalleryCategory.audio], 1);
    expect(s.mediaCounts[GalleryCategory.documents], 1);
    expect(s.mediaCounts[GalleryCategory.other], 1);
    expect(s.availableMedia, 6);
  });

  test('reports missing and omitted attachments separately', () async {
    final s = await stats.load(chat);

    expect(s.missingMedia, 2);
    expect(s.omittedMedia, 1);
  });

  test('available counts agree with the media gallery', () async {
    final s = await stats.load(chat);
    final counts = await MediaGalleryRepository(env.db).counts(chat);

    expect(s.mediaCounts, counts);
  });

  test('counts bookmarks for this conversation only', () async {
    final other = await seedConversation(env, count: 2, name: 'Other');
    final bookmarks = BookmarkRepository(env.db);
    await bookmarks.add(await messageIdForSeq(env, chat, 1));
    await bookmarks.add(await messageIdForSeq(env, chat, 9));
    await bookmarks.add(await messageIdForSeq(env, other, 0));

    expect((await stats.load(chat)).bookmarks, 2);
    expect((await stats.load(other)).bookmarks, 1);
  });

  test('message count and dates come from the conversation record and match the messages', () async {
    final details = (await ConversationDetailsRepository(env.db).load(chat))!;
    final rows = await env.db.select(env.db.messages).get();

    expect(details.messageCount, 10);
    expect(
      details.messageCount,
      rows.where((m) => m.conversationId == chat).length,
    );
    expect(details.firstMessageAt, DateTime.utc(2026, 2, 1, 8));
    expect(details.lastMessageAt, DateTime.utc(2026, 3, 5, 18, 30));
    expect(details.availableMedia, 6);
    expect(details.missingMedia, 2);
    expect(details.omittedMedia, 1);
    expect(details.title, 'Family');
  });

  test('a conversation without attachments has zero counts', () async {
    final plain = await seedConversation(env, count: 5, name: 'Plain');

    final s = await stats.load(plain);

    expect(s.availableMedia, 0);
    expect(s.missingMedia, 0);
    expect(s.bookmarks, 0);
  });
}
