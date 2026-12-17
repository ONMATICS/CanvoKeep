import 'dart:convert';

import 'package:chat_archive/data/repositories/conversation_appearance_repository.dart';
import 'package:chat_archive/data/repositories/conversation_details_repository.dart';
import 'package:chat_archive/data/db/app_database.dart';
import 'package:chat_archive/features/appearance/domain/conversation_appearance.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late ConversationAppearanceRepository repository;
  late int chat;
  late int other;

  setUp(() async {
    env = TestEnv.create();
    repository = ConversationAppearanceRepository(env.db);
    chat = await seedConversation(env, count: 3, name: 'Chat');
    other = await seedConversation(env, count: 3, name: 'Other');
  });
  tearDown(() => env.dispose());

  Future<String?> rawTheme(int id) async => (await (env.db.select(
    env.db.conversations,
  )..where((c) => c.id.equals(id))).getSingle()).themeJson;

  test('a new conversation has the default appearance', () async {
    expect(await repository.load(chat), const ConversationAppearance());
    expect(await rawTheme(chat), isNull);
  });

  test('saved customization persists and is read back', () async {
    const appearance = ConversationAppearance(
      backgroundId: 'sage',
      incomingId: 'sky',
      outgoingId: 'rose',
    );

    await repository.save(chat, appearance);

    expect(await repository.load(chat), appearance);
    expect(jsonDecode((await rawTheme(chat))!), {
      'background': 'sage',
      'incoming': 'sky',
      'outgoing': 'rose',
    });
  });

  test('each conversation is customized independently', () async {
    await repository.save(
      chat,
      const ConversationAppearance(backgroundId: 'sand'),
    );
    await repository.save(
      other,
      const ConversationAppearance(outgoingId: 'mint'),
    );

    expect((await repository.load(chat)).backgroundId, 'sand');
    expect((await repository.load(chat)).outgoingId, isNull);
    expect((await repository.load(other)).backgroundId, isNull);
    expect((await repository.load(other)).outgoingId, 'mint');
  });

  test('restoring the default removes the customization', () async {
    await repository.save(
      chat,
      const ConversationAppearance(backgroundId: 'sand', incomingId: 'ink'),
    );

    await repository.reset(chat);

    expect(await repository.load(chat), const ConversationAppearance());
    expect(await rawTheme(chat), isNull);
  });

  test('keeps other settings stored in the same column', () async {
    await ConversationDetailsRepository(env.db).setOwner(chat, 'Sam');

    await repository.save(
      chat,
      const ConversationAppearance(backgroundId: 'mist'),
    );
    expect(jsonDecode((await rawTheme(chat))!), {
      'ownerSender': 'Sam',
      'background': 'mist',
    });

    await repository.reset(chat);
    expect(jsonDecode((await rawTheme(chat))!), {'ownerSender': 'Sam'});
    expect(
      (await ConversationDetailsRepository(env.db).load(chat))!.ownerSender,
      'Sam',
    );
  });

  test('changing the owner keeps the appearance', () async {
    await repository.save(
      chat,
      const ConversationAppearance(outgoingId: 'peach'),
    );

    await ConversationDetailsRepository(env.db).setOwner(chat, 'Lee');

    expect((await repository.load(chat)).outgoingId, 'peach');
  });

  test(
    'group conversation metadata persists alongside appearance and owner',
    () async {
      final details = ConversationDetailsRepository(env.db);
      expect((await details.load(chat))!.isGroup, isFalse);

      await details.setOwner(chat, 'Sam');
      await details.setIsGroup(chat, true);
      await repository.save(
        chat,
        const ConversationAppearance(backgroundId: 'sage'),
      );

      expect((await details.load(chat))!.isGroup, isTrue);
      expect((await details.load(chat))!.ownerSender, 'Sam');
      expect((await repository.load(chat)).backgroundId, 'sage');
    },
  );

  test(
    'unknown palette ids and corrupt JSON fall back to the default',
    () async {
      await (env.db.update(
        env.db.conversations,
      )..where((c) => c.id.equals(chat))).write(
        ConversationsCompanion(
          themeJson: Value(jsonEncode({'background': 'neon', 'incoming': 5})),
        ),
      );
      await (env.db.update(env.db.conversations)
            ..where((c) => c.id.equals(other)))
          .write(const ConversationsCompanion(themeJson: Value('{broken')));

      expect(await repository.load(chat), const ConversationAppearance());
      expect(await repository.load(other), const ConversationAppearance());
    },
  );

  test('saving for a missing conversation does nothing', () async {
    await expectLater(
      repository.save(9999, const ConversationAppearance(backgroundId: 'sand')),
      completes,
    );
  });

  test('watch emits only when that conversation appearance changes', () async {
    final emitted = <ConversationAppearance>[];
    final sub = repository.watch(chat).listen(emitted.add);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    await repository.save(
      other,
      const ConversationAppearance(backgroundId: 'ink'),
    );
    await ConversationDetailsRepository(env.db).setOwner(chat, 'Sam');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await repository.save(
      chat,
      const ConversationAppearance(backgroundId: 'sand'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();

    expect(emitted, [
      const ConversationAppearance(),
      const ConversationAppearance(backgroundId: 'sand'),
    ]);
  });
}
