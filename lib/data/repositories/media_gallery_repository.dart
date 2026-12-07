import 'package:drift/drift.dart';

import '../../features/gallery/domain/gallery_models.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

class MediaGalleryRepository {
  MediaGalleryRepository(this._db);

  final AppDatabase _db;

  Future<GalleryPage> page(
    int conversationId,
    GalleryCategory category, {
    GalleryCursor? before,
    int limit = 60,
  }) async {
    final kinds = category.kinds.map((k) => k.index).toList();
    final placeholders = List.filled(kinds.length, '?').join(', ');
    final variables = <Variable>[
      Variable<int>(conversationId),
      Variable<int>(Availability.available.index),
      for (final k in kinds) Variable<int>(k),
    ];
    final sql = StringBuffer('''
SELECT a.id AS attachment_id, a.message_id AS message_id, a.original_filename AS filename,
       a.media_type AS media_type, a.local_path AS local_path, a.thumbnail_path AS thumbnail_path,
       a.size_bytes AS size_bytes, m.seq AS seq, m.sent_at AS sent_at, m.sender AS sender
FROM messages m
JOIN media_attachments a ON a.message_id = m.id
WHERE m.conversation_id = ? AND a.availability = ? AND a.media_type IN ($placeholders)
''');
    if (before != null) {
      sql.write('AND m.seq <= ? AND (m.seq < ? OR a.id < ?) ');
      variables
        ..add(Variable<int>(before.seq))
        ..add(Variable<int>(before.seq))
        ..add(Variable<int>(before.attachmentId));
    }
    sql.write('ORDER BY m.seq DESC, a.id DESC LIMIT ?');
    variables.add(Variable<int>(limit + 1));

    final rows = await _db
        .customSelect(sql.toString(), variables: variables)
        .get();
    final hasMore = rows.length > limit;
    final items = rows
        .take(limit)
        .map((r) => _map(r, conversationId))
        .toList(growable: false);
    return GalleryPage(
      items: items,
      hasMore: hasMore,
      cursor: items.isEmpty
          ? null
          : GalleryCursor(items.last.seq, items.last.attachmentId),
    );
  }

  Future<Map<GalleryCategory, int>> counts(int conversationId) async {
    final rows = await _db
        .customSelect(
          '''
SELECT a.media_type AS media_type, COUNT(*) AS c
FROM media_attachments a JOIN messages m ON m.id = a.message_id
WHERE m.conversation_id = ? AND a.availability = ?
GROUP BY a.media_type
''',
          variables: [
            Variable<int>(conversationId),
            Variable<int>(Availability.available.index),
          ],
        )
        .get();

    final result = {for (final c in GalleryCategory.values) c: 0};
    for (final row in rows) {
      final index = row.read<int>('media_type');
      final kind = index >= 0 && index < MediaKind.values.length
          ? MediaKind.values[index]
          : MediaKind.other;
      final category = GalleryCategory.of(kind);
      result[category] = result[category]! + row.read<int>('c');
    }
    return result;
  }

  GalleryItem _map(QueryRow row, int conversationId) {
    final index = row.read<int>('media_type');
    return GalleryItem(
      attachmentId: row.read<int>('attachment_id'),
      messageId: row.read<int>('message_id'),
      conversationId: conversationId,
      seq: row.read<int>('seq'),
      filename: row.read<String>('filename'),
      kind: index >= 0 && index < MediaKind.values.length
          ? MediaKind.values[index]
          : MediaKind.other,
      sentAt: DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('sent_at') * 1000,
        isUtc: true,
      ),
      localPath: row.readNullable<String>('local_path'),
      thumbnailPath: row.readNullable<String>('thumbnail_path'),
      sizeBytes: row.readNullable<int>('size_bytes'),
      sender: row.readNullable<String>('sender'),
    );
  }
}
