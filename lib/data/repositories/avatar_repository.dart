import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/app_database.dart';

class AvatarRepository {
  AvatarRepository(this._db);

  final AppDatabase _db;

  Future<String?> get(int conversationId) async {
    final row = await (_db.select(
      _db.conversations,
    )..where((c) => c.id.equals(conversationId))).getSingleOrNull();
    return row?.avatarPath;
  }

  Future<void> set(int conversationId, String? reference) async {
    await (_db.update(_db.conversations)
          ..where((c) => c.id.equals(conversationId)))
        .write(ConversationsCompanion(avatarPath: Value(reference)));
  }

  Stream<Map<int, String?>> watchAll() {
    return _db
        .customSelect(
          'SELECT id, avatar_path FROM conversations',
          readsFrom: {_db.conversations},
        )
        .watch()
        .map(
          (rows) => {
            for (final r in rows)
              r.read<int>('id'): r.readNullable<String>('avatar_path'),
          },
        )
        .distinct(mapEquals);
  }
}
