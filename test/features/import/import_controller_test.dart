import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/app_database.dart';
import 'package:chat_archive/features/import/application/archive_picker.dart';
import 'package:chat_archive/features/import/application/import_controller.dart';
import 'package:chat_archive/features/import/application/import_state.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:path/path.dart' as p;

import '../../support/zip_fixtures.dart';

class FakePicker implements ArchivePicker {
  FakePicker(this.files);

  final List<PickedArchive> files;
  bool cleaned = false;

  @override
  Future<List<PickedArchive>> pick() async => files;

  @override
  Future<void> cleanup() async => cleaned = true;
}

void main() {
  late Directory tmp;
  late FakePicker picker;
  late ProviderContainer container;
  late Future<void> databaseClosed;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('wa_controller_test_');
    Directory(p.join(tmp.path, 'storage')).createSync();
    picker = FakePicker([]);
    container = ProviderContainer(overrides: [
      privateStorageProvider.overrideWithValue(PrivateStorage(Directory(p.join(tmp.path, 'storage')))),
      appDatabaseProvider.overrideWith((ref) {
        final db = AppDatabase(NativeDatabase.memory());
        ref.onDispose(() {
          databaseClosed = db.close();
        });
        return db;
      }),
      archivePickerProvider.overrideWithValue(picker),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await databaseClosed;
    await tmp.delete(recursive: true);
  });

  PickedArchive archive(String name, List<int> bytes) {
    final file = writeBytes(tmp, name, bytes);
    return PickedArchive(path: file.path, name: name);
  }

  test('imports several archives one after another and reports duplicates', () async {
    final a = archive('a.zip', buildZipBytes({'WhatsApp Chat with Sam.txt': chatBytes(sampleChat())}));
    final b = archive(
      'b.zip',
      buildZipBytes({'WhatsApp Chat with Lee.txt': chatBytes('7/1/26, 8:00 PM - Lee: hi')}),
    );
    final copyOfA = archive('a copy.zip', File(a.path).readAsBytesSync());
    picker.files.addAll([a, b, copyOfA]);

    await container.read(importControllerProvider.notifier).pickAndImport();

    final state = container.read(importControllerProvider);
    expect(state.phase, ImportRunPhase.finished);
    expect(state.imported.map((c) => c.title), ['Sam', 'Lee']);
    expect(state.failures.single.code, ImportErrorCode.duplicate);
    expect(state.failures.single.conversationId, state.imported.first.conversationId);
    expect(picker.cleaned, isTrue);
  });

  test('rejects files that are not ZIP archives before importing', () async {
    picker.files.add(archive('notes.zip', List.filled(100, 1)));

    await container.read(importControllerProvider.notifier).pickAndImport();

    final state = container.read(importControllerProvider);
    expect(state.imported, isEmpty);
    expect(state.failures, hasLength(1));
  });

  test('cancel stops the queue and returns to idle when nothing was imported', () async {
    final big = archive(
      'big.zip',
      buildZipBytes({
        'WhatsApp Chat with Sam.txt': chatBytes(generatedChatLines(30000).join('\n')),
        'IMG-0.jpg': List.filled(1000, 1),
        'IMG-1.jpg': List.filled(1000, 2),
      }),
    );
    final controller = container.read(importControllerProvider.notifier);
    final sub = container.listen<ImportUiState>(importControllerProvider, (previous, next) {
      if (next.isRunning && next.stage == ImportPhase.extracting) controller.cancel();
    });

    await controller.importArchives([big]);
    sub.close();

    expect(container.read(importControllerProvider).phase, ImportRunPhase.idle);
  });
}
