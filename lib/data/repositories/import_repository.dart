import 'package:drift/drift.dart';

import '../../features/import/domain/import_models.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

class ImportRepository {
  ImportRepository(this._db);

  final AppDatabase _db;

  Future<Conversation?> findByFingerprint(String fingerprint) {
    return (_db.select(_db.conversations)
          ..where((c) => c.archiveFingerprint.equals(fingerprint)))
        .getSingleOrNull();
  }

  Future<int> createImporting({required String originalName, required String fingerprint}) {
    return _db.into(_db.conversations).insert(
          ConversationsCompanion.insert(
            originalName: originalName,
            importedAt: DateTime.now().toUtc(),
            archiveFingerprint: fingerprint,
          ),
        );
  }

  Future<void> insertBatch(int conversationId, List<ImportRow> rows) {
    if (rows.isEmpty) return Future.value();
    return _db.transaction(() async {
      await _db.batch((b) {
        b.insertAll(_db.messages, [
          for (final r in rows)
            MessagesCompanion.insert(
              conversationId: conversationId,
              seq: r.seq,
              sentAt: r.sentAt,
              type: r.kind.index,
              sender: Value(r.sender),
              body: Value(r.body),
            ),
        ]);
      });

      final withMedia = rows.where((r) => r.media != null).toList();
      if (withMedia.isEmpty) return;

      final idRows = await (_db.selectOnly(_db.messages)
            ..addColumns([_db.messages.id, _db.messages.seq])
            ..where(_db.messages.conversationId.equals(conversationId) &
                _db.messages.seq.isBetweenValues(rows.first.seq, rows.last.seq)))
          .get();
      final idBySeq = {
        for (final row in idRows) row.read(_db.messages.seq)!: row.read(_db.messages.id)!,
      };

      await _db.batch((b) {
        b.insertAll(_db.mediaAttachments, [
          for (final r in withMedia)
            MediaAttachmentsCompanion.insert(
              messageId: idBySeq[r.seq]!,
              originalFilename: Value(r.media!.originalFilename),
              mediaType: r.media!.kind.index,
              availability: r.media!.availability.index,
              localPath: Value(r.media!.relativePath),
              sizeBytes: Value(r.media!.sizeBytes),
            ),
        ]);
      });
    });
  }

  Future<void> markComplete(
    int conversationId, {
    required String originalName,
    required int messageCount,
    required DateTime? firstAt,
    required DateTime? lastAt,
  }) async {
    await (_db.update(_db.conversations)..where((c) => c.id.equals(conversationId))).write(
      ConversationsCompanion(
        originalName: Value(originalName),
        messageCount: Value(messageCount),
        firstMessageAt: Value(firstAt),
        lastMessageAt: Value(lastAt),
        importStatus: Value(ImportStatus.complete.index),
      ),
    );
  }

  Future<void> deleteConversation(int conversationId) async {
    await (_db.delete(_db.conversations)..where((c) => c.id.equals(conversationId))).go();
  }

  Future<List<int>> incompleteIds() async {
    final rows = await (_db.selectOnly(_db.conversations)
          ..addColumns([_db.conversations.id])
          ..where(_db.conversations.importStatus.equals(ImportStatus.complete.index).not()))
        .get();
    return [for (final r in rows) r.read(_db.conversations.id)!];
  }

  Future<Set<int>> completeIds() async {
    final rows = await (_db.selectOnly(_db.conversations)
          ..addColumns([_db.conversations.id])
          ..where(_db.conversations.importStatus.equals(ImportStatus.complete.index)))
        .get();
    return {for (final r in rows) r.read(_db.conversations.id)!};
  }
}
