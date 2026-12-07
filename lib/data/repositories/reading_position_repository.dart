import 'package:drift/drift.dart';

import '../db/app_database.dart';

class ReadingPositionRepository {
  ReadingPositionRepository(this._db);

  final AppDatabase _db;

  Future<int?> lastReadMessageId(int conversationId) async {
    final row = await (_db.select(_db.readingPositions)
          ..where((p) => p.conversationId.equals(conversationId)))
        .getSingleOrNull();
    return row?.lastReadMessageId;
  }

  Future<void> save(int conversationId, int messageId) {
    return _db.into(_db.readingPositions).insertOnConflictUpdate(
          ReadingPositionsCompanion.insert(
            conversationId: Value(conversationId),
            lastReadMessageId: Value(messageId),
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }
}
