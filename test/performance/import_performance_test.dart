@Tags(['performance'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/import/domain/chat_parser.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';

import '../support/test_env.dart';
import '../support/zip_fixtures.dart';

const _messageCount = 100000;
final Object _skip = Platform.environment['RUN_PERFORMANCE_TESTS'] == '1'
    ? false
    : 'Set RUN_PERFORMANCE_TESTS=1 to run performance tests';

void main() {
  late TestEnv env;

  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  test('parses 100,000 messages as a stream', () async {
    final watch = Stopwatch()..start();
    var count = 0;
    var lastSeq = -1;
    await for (final m in const ChatParser().parseStream(Stream.fromIterable(generatedChatLines(_messageCount)))) {
      count++;
      lastSeq = m.seq;
    }
    watch.stop();

    expect(count, _messageCount);
    expect(lastSeq, _messageCount - 1);
    // ignore: avoid_print
    print('parse: ${watch.elapsedMilliseconds} ms');
  }, skip: _skip, timeout: const Timeout(Duration(minutes: 2)));

  test('inserts 100,000 messages in batches and paginates with a keyset', () async {
    final id = await env.repo.createImporting(originalName: 'perf', fingerprint: 'b' * 64);
    final base = DateTime.utc(2026, 1, 1);
    final watch = Stopwatch()..start();

    for (var start = 0; start < _messageCount; start += 1000) {
      await env.repo.insertBatch(id, [
        for (var i = start; i < start + 1000; i++)
          ImportRow(
            seq: i,
            sentAt: base.add(Duration(minutes: i)),
            kind: MessageKind.text,
            body: 'message number $i',
            sender: 'Alice',
          ),
      ]);
    }
    await env.repo.markComplete(
      id,
      originalName: 'perf',
      messageCount: _messageCount,
      firstAt: base,
      lastAt: base.add(const Duration(minutes: _messageCount - 1)),
    );
    watch.stop();

    expect(await env.messageCount(id), _messageCount);
    // ignore: avoid_print
    print('insert: ${watch.elapsedMilliseconds} ms');

    const sql = 'SELECT seq FROM messages WHERE conversation_id = ? AND seq < ? ORDER BY seq DESC LIMIT 50';
    final vars = [Variable<int>(id), const Variable<int>(_messageCount - 10)];
    final page = Stopwatch()..start();
    final rows = await env.db.customSelect(sql, variables: vars).get();
    page.stop();

    expect(rows, hasLength(50));
    expect(rows.first.read<int>('seq'), _messageCount - 11);
    expect(page.elapsedMilliseconds, lessThan(200));

    final plan = await env.db.customSelect('EXPLAIN QUERY PLAN $sql', variables: vars).get();
    expect(plan.map((r) => r.read<String>('detail')).join(' '), contains('INDEX'));
  }, skip: _skip, timeout: const Timeout(Duration(minutes: 5)));

  test('imports a 100,000-message archive end to end', () async {
    final media = <String, List<int>>{
      for (var i = 0; i < _messageCount ~/ 1000; i++) 'IMG-$i.jpg': List.filled(256, i % 255),
    };
    final zip = env.writeZip('perf.zip', {
      'WhatsApp Chat with Perf.txt': utf8.encode(generatedChatLines(_messageCount).join('\n')),
      ...media,
    });

    final watch = Stopwatch()..start();
    final result = await env.service.import(zip.path);
    watch.stop();

    expect(result.messageCount, _messageCount);
    expect(result.mediaCount, _messageCount ~/ 1000);
    expect(result.missingMediaCount, 0);
    expect(await env.messageCount(result.conversationId), _messageCount);
    // ignore: avoid_print
    print('import: ${watch.elapsedMilliseconds} ms');
  }, skip: _skip, timeout: const Timeout(Duration(minutes: 5)));
}
