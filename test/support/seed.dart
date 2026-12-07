import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';

import 'test_env.dart';

int _counter = 0;

Future<int> seedRows(
  TestEnv env,
  List<ImportRow> Function(int conversationId) rowsFor, {
  String name = 'Seed',
  int batchSize = 1000,
}) async {
  final id = await env.repo.createImporting(
    originalName: name,
    fingerprint: 'seed-${_counter++}-$name',
  );
  final rows = rowsFor(id);
  for (var i = 0; i < rows.length; i += batchSize) {
    final end = i + batchSize > rows.length ? rows.length : i + batchSize;
    await env.repo.insertBatch(id, rows.sublist(i, end));
  }
  await env.repo.markComplete(
    id,
    originalName: name,
    messageCount: rows.length,
    firstAt: rows.isEmpty ? null : rows.first.sentAt,
    lastAt: rows.isEmpty ? null : rows.last.sentAt,
  );
  return id;
}

Future<int> seedConversation(
  TestEnv env, {
  required int count,
  String name = 'Seed',
  Duration step = const Duration(minutes: 1),
}) {
  final base = DateTime.utc(2026, 1, 1);
  return seedRows(
    env,
    (_) => [
      for (var i = 0; i < count; i++)
        ImportRow(
          seq: i,
          sentAt: base.add(step * i),
          kind: MessageKind.text,
          body: 'message $i',
          sender: i.isEven ? 'Alice' : 'Bob',
        ),
    ],
    name: name,
  );
}

Future<int> messageIdForSeq(TestEnv env, int conversationId, int seq) async {
  final rows = await env.db.select(env.db.messages).get();
  return rows.firstWhere((m) => m.conversationId == conversationId && m.seq == seq).id;
}
