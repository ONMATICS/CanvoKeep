import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/import/application/import_service.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:path/path.dart' as p;

import '../../support/test_env.dart';
import '../../support/zip_fixtures.dart';

Matcher importError(ImportErrorCode code) =>
    isA<ImportException>().having((e) => e.code, 'code', code);

void main() {
  late TestEnv env;

  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  Map<String, List<int>> fullArchive() => {
        'WhatsApp Chat with Sam.txt': chatBytes(sampleChat()),
        'IMG-0001.jpg': [1, 2, 3, 4],
        'PTT-0002.opus': [5, 6, 7],
      };

  group('valid import', () {
    test('commits conversation, messages, media and search index', () async {
      final zip = env.writeZip('chat.zip', fullArchive());
      final phases = <ImportPhase>[];

      final result = await env.service.import(zip.path, onProgress: (e) => phases.add(e.phase));

      expect(result.messageCount, 5);
      expect(result.mediaCount, 2);
      expect(result.missingMediaCount, 0);
      expect(phases.first, ImportPhase.hashing);
      expect(phases.last, ImportPhase.finalizing);

      final conversation = await (env.db.select(env.db.conversations)).getSingle();
      expect(conversation.importStatus, ImportStatus.complete.index);
      expect(conversation.originalName, 'Sam');
      expect(conversation.messageCount, 5);
      expect(conversation.firstMessageAt!.toUtc(), DateTime.utc(2026, 6, 22, 15, 53));
      expect(conversation.lastMessageAt!.toUtc(), DateTime.utc(2026, 6, 22, 15, 57));

      final messages = await (env.db.select(env.db.messages)
            ..orderBy([(m) => OrderingTerm.asc(m.seq)]))
          .get();
      expect(messages.map((m) => m.seq), [0, 1, 2, 3, 4]);
      expect(messages[1].body, 'multi\nline message');
      expect(messages[0].sender, 'Epilogue 📜');
      expect(messages[4].type, MessageKind.system.index);
      expect(messages[2].type, MessageKind.media.index);

      final media = await env.db.select(env.db.mediaAttachments).get();
      expect(media, hasLength(2));
      for (final row in media) {
        expect(row.availability, Availability.available.index);
        expect(env.storage.resolve(row.localPath!).existsSync(), isTrue);
      }
      expect(
        env.storage.resolve(media.firstWhere((m) => m.originalFilename == 'IMG-0001.jpg').localPath!).readAsBytesSync(),
        [1, 2, 3, 4],
      );

      final chatCopy = File(p.join(env.storage.conversationDir(result.conversationId).path, 'chat.txt'));
      expect(chatCopy.existsSync(), isFalse);

      final fts = await env.db
          .customSelect("SELECT COUNT(*) AS c FROM messages_fts WHERE messages_fts MATCH 'hello'")
          .getSingle();
      expect(fts.read<int>('c'), 1);
    });

    test('stored message count matches database rows', () async {
      final text = [
        sampleChat(),
        '6/23/26, 9:00 AM - Sam: ',
        '6/23/26, 9:01 AM - Sam: 😀 https://example.com',
        '6/23/26, 9:02 AM - You deleted this message',
      ].join('\n');
      final zip = env.writeZip('counts.zip', {'_chat.txt': chatBytes(text)});

      final result = await env.service.import(zip.path);

      expect(result.messageCount, 8);
      expect(await env.messageCount(result.conversationId), 8);
      final conversation = await env.db.select(env.db.conversations).getSingle();
      expect(conversation.messageCount, 8);
    });
  });

  group('attachments', () {
    test('keeps the message and marks a missing attachment unavailable', () async {
      final zip = env.writeZip('missing.zip', {
        'WhatsApp Chat with Sam.txt': chatBytes(sampleChat()),
        'IMG-0001.jpg': [1, 2, 3],
      });

      final result = await env.service.import(zip.path);

      expect(result.messageCount, 5);
      expect(result.mediaCount, 2);
      expect(result.missingMediaCount, 1);

      final media = await env.db.select(env.db.mediaAttachments).get();
      final missing = media.singleWhere((m) => m.originalFilename == 'PTT-0002.opus');
      expect(missing.availability, Availability.missing.index);
      expect(missing.localPath, isNull);
      expect(await env.messageCount(result.conversationId), 5);
    });
  });

  group('invalid archives', () {
    Future<void> expectNothingLeftBehind() async {
      expect(await env.conversationCount(), 0);
      final chats = Directory(p.join(env.storage.root.path, 'chats'));
      expect(!chats.existsSync() || chats.listSync().isEmpty, isTrue);
    }

    test('rejects a truncated ZIP', () async {
      final bytes = buildZipBytes(fullArchive());
      final file = writeBytes(env.inputs, 'truncated.zip', bytes.sublist(0, bytes.length ~/ 2));

      await expectLater(env.service.import(file.path), throwsA(importError(ImportErrorCode.corruptArchive)));
      await expectNothingLeftBehind();
    });

    test('rejects a file that is not a ZIP', () async {
      final file = writeBytes(env.inputs, 'garbage.zip', List.filled(512, 7));

      await expectLater(env.service.import(file.path), throwsA(importError(ImportErrorCode.corruptArchive)));
      await expectNothingLeftBehind();
    });

    for (final unsafe in ['../evil.txt', 'a/../../evil.txt', '/abs/evil.txt', r'..\evil.txt', r'C:\evil.txt']) {
      test('rejects unsafe entry path $unsafe', () async {
        final zip = env.writeZip('unsafe.zip', {
          'WhatsApp Chat with Sam.txt': chatBytes(sampleChat()),
          unsafe: [1, 2, 3],
        });

        await expectLater(env.service.import(zip.path), throwsA(importError(ImportErrorCode.unsafePath)));
        await expectNothingLeftBehind();

        final escaped = env.tmp
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => p.basename(f.path) == 'evil.txt');
        expect(escaped, isEmpty);
      });
    }

    test('rejects an archive without a chat file', () async {
      final zip = env.writeZip('nochat.zip', {'IMG-0001.jpg': [1, 2, 3]});

      await expectLater(env.service.import(zip.path), throwsA(importError(ImportErrorCode.noChatFile)));
      await expectNothingLeftBehind();
    });

    test('rejects a chat file with no messages', () async {
      final zip = env.writeZip('empty.zip', {'_chat.txt': chatBytes('just some text\nwithout headers')});

      await expectLater(env.service.import(zip.path), throwsA(importError(ImportErrorCode.noMessages)));
      await expectNothingLeftBehind();
    });

    test('rejects a missing file', () async {
      await expectLater(
        env.service.import(p.join(env.inputs.path, 'nope.zip')),
        throwsA(importError(ImportErrorCode.fileNotFound)),
      );
    });
  });

  group('duplicates', () {
    test('detects the same archive by content, even under another name', () async {
      final first = env.writeZip('chat.zip', fullArchive());
      final copy = first.copySync(p.join(env.inputs.path, 'renamed copy 📜.zip'));

      final original = await env.service.import(first.path);

      await expectLater(
        env.service.import(copy.path),
        throwsA(
          isA<ImportException>()
              .having((e) => e.code, 'code', ImportErrorCode.duplicate)
              .having((e) => e.conversationId, 'conversationId', original.conversationId),
        ),
      );
      expect(await env.conversationCount(), 1);
      expect(await env.messageCount(original.conversationId), 5);
    });

    test('imports different archives as separate conversations', () async {
      final a = env.writeZip('a.zip', fullArchive());
      final b = env.writeZip('b.zip', {
        'WhatsApp Chat with Lee.txt': chatBytes('7/1/26, 8:00 PM - Lee: hi'),
      });

      final first = await env.service.import(a.path);
      final second = await env.service.import(b.path);

      expect(first.conversationId, isNot(second.conversationId));
      expect(await env.conversationCount(), 2);
    });
  });

  group('cancellation', () {
    test('cancelling mid-import leaves no conversation or files', () async {
      final zip = env.writeZip('big.zip', {
        'WhatsApp Chat with Sam.txt': chatBytes(generatedChatLines(30000).join('\n')),
        'IMG-0.jpg': List.filled(1000, 1),
        'IMG-1.jpg': List.filled(1000, 2),
        'IMG-2.jpg': List.filled(1000, 3),
      });
      final token = CancelToken();

      await expectLater(
        env.service.import(
          zip.path,
          cancel: token,
          onProgress: (e) {
            if (e.phase == ImportPhase.extracting || e.phase == ImportPhase.parsing) token.cancel();
          },
        ),
        throwsA(importError(ImportErrorCode.cancelled)),
      );

      expect(await env.conversationCount(), 0);
      expect(await env.repo.incompleteIds(), isEmpty);
      final chats = Directory(p.join(env.storage.root.path, 'chats'));
      expect(!chats.existsSync() || chats.listSync().isEmpty, isTrue);
    });

    test('a pre-cancelled token never starts the import', () async {
      final zip = env.writeZip('chat.zip', fullArchive());
      final token = CancelToken()..cancel();

      await expectLater(
        env.service.import(zip.path, cancel: token),
        throwsA(importError(ImportErrorCode.cancelled)),
      );
      expect(await env.conversationCount(), 0);
    });
  });

  group('interrupted imports', () {
    test('recoverInterrupted removes unfinished rows and orphan folders only', () async {
      final done = await env.service.import(env.writeZip('chat.zip', fullArchive()).path);

      final unfinishedId = await env.repo.createImporting(originalName: 'half', fingerprint: 'a' * 64);
      final unfinishedDir = env.storage.conversationDir(unfinishedId);
      File(p.join(unfinishedDir.path, 'media', 'x.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      final orphanDir = env.storage.conversationDir(9999)..createSync(recursive: true);

      await env.service.recoverInterrupted();

      expect(await env.repo.incompleteIds(), isEmpty);
      expect(unfinishedDir.existsSync(), isFalse);
      expect(orphanDir.existsSync(), isFalse);
      expect(env.storage.conversationDir(done.conversationId).existsSync(), isTrue);
      expect(await env.conversationCount(), 1);
      expect(await env.messageCount(done.conversationId), 5);
    });

    test('an archive can be imported again after an interrupted attempt', () async {
      final file = env.writeZip('chat.zip', fullArchive());
      final fingerprint = sha256.convert(file.readAsBytesSync()).toString();
      final staleId = await env.repo.createImporting(originalName: 'stale', fingerprint: fingerprint);
      File(p.join(env.storage.conversationDir(staleId).path, 'chat.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('partial');

      final result = await env.service.import(file.path);

      expect(result.messageCount, 5);
      expect(await env.conversationCount(), 1);
      expect(await env.repo.incompleteIds(), isEmpty);
      expect(env.storage.conversationDir(staleId).existsSync(), staleId == result.conversationId);
    });
  });
}
