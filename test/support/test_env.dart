import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:chat_archive/data/db/app_database.dart';
import 'package:chat_archive/data/repositories/import_repository.dart';
import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/import/application/import_service.dart';
import 'package:path/path.dart' as p;

import 'zip_fixtures.dart';

class TestEnv {
  TestEnv._(this.tmp, this.inputs, this.storage, this.db, this.repo, this.service);

  final Directory tmp;
  final Directory inputs;
  final PrivateStorage storage;
  final AppDatabase db;
  final ImportRepository repo;
  final ImportService service;

  static TestEnv create() {
    final tmp = Directory.systemTemp.createTempSync('wa_import_test_');
    final storageDir = Directory(p.join(tmp.path, 'storage'))..createSync();
    final inputs = Directory(p.join(tmp.path, 'inputs'))..createSync();
    final storage = PrivateStorage(storageDir);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = ImportRepository(db);
    final service = ImportService(repository: repo, storage: storage);
    return TestEnv._(tmp, inputs, storage, db, repo, service);
  }

  File writeZip(String name, Map<String, List<int>> files) =>
      writeBytes(inputs, name, buildZipBytes(files));

  Future<int> conversationCount() async =>
      (await db.select(db.conversations).get()).length;

  Future<int> messageCount(int conversationId) async {
    final row = await db.customSelect(
      'SELECT COUNT(*) AS c FROM messages WHERE conversation_id = ?',
      variables: [Variable<int>(conversationId)],
    ).getSingle();
    return row.read<int>('c');
  }

  Future<void> dispose() async {
    await db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  }
}
