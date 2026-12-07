import 'package:chat_archive/data/repositories/reading_position_repository.dart';
import 'package:chat_archive/data/repositories/reading_progress_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

void main() {
  late TestEnv env;
  late ReadingProgressRepository progress;
  late ReadingPositionRepository positions;
  late int chat;

  setUp(() async {
    env = TestEnv.create();
    progress = ReadingProgressRepository(env.db);
    positions = ReadingPositionRepository(env.db);
    chat = await seedConversation(env, count: 100, name: 'Chat');
  });
  tearDown(() => env.dispose());

  Future<Map<int, double>> current() => progress.watchAll().first;

  test('chats without a saved position have no progress', () async {
    expect(await current(), isEmpty);
  });

  test('progress is the saved position within the whole chat', () async {
    await positions.save(chat, await messageIdForSeq(env, chat, 49));

    expect((await current())[chat], closeTo(0.5, 1e-9));
  });

  test('the last message means fully read', () async {
    await positions.save(chat, await messageIdForSeq(env, chat, 99));

    expect((await current())[chat], 1.0);
  });

  test('the first message is a tiny but real progress value', () async {
    await positions.save(chat, await messageIdForSeq(env, chat, 0));

    expect((await current())[chat], closeTo(0.01, 1e-9));
  });

  test('each conversation tracks its own position', () async {
    final other = await seedConversation(env, count: 10, name: 'Other');
    await positions.save(chat, await messageIdForSeq(env, chat, 24));
    await positions.save(other, await messageIdForSeq(env, other, 4));

    final map = await current();

    expect(map[chat], closeTo(0.25, 1e-9));
    expect(map[other], closeTo(0.5, 1e-9));
  });

  test('a deleted position message removes the indicator', () async {
    final id = await messageIdForSeq(env, chat, 30);
    await positions.save(chat, id);

    await (env.db.delete(env.db.messages)..where((m) => m.id.equals(id))).go();

    expect(await current(), isEmpty);
  });

  test('updates as the reading position moves', () async {
    final emitted = <double?>[];
    final sub = progress.watchAll().listen((m) => emitted.add(m[chat]));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    await positions.save(chat, await messageIdForSeq(env, chat, 9));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await positions.save(chat, await messageIdForSeq(env, chat, 19));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();

    expect(emitted, [null, closeTo(0.1, 1e-9), closeTo(0.2, 1e-9)]);
  });
}
