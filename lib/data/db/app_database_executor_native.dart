import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

QueryExecutor openAppDatabase(String supportPath) {
  return NativeDatabase.createInBackground(
    File(p.join(supportPath, 'archive.sqlite')),
    setup: (db) => db.execute('PRAGMA journal_mode = WAL'),
  );
}
