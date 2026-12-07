import 'package:drift/drift.dart';

import '../../features/gallery/domain/gallery_models.dart';
import '../../features/info/domain/conversation_stats.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

class ConversationStatsRepository {
  ConversationStatsRepository(this._db);

  final AppDatabase _db;

  Future<ConversationStats> load(int conversationId) async {
    final rows = await _db
        .customSelect(
          '''
SELECT a.availability AS availability, a.media_type AS media_type, COUNT(*) AS c
FROM media_attachments a JOIN messages m ON m.id = a.message_id
WHERE m.conversation_id = ?
GROUP BY a.availability, a.media_type
''',
          variables: [Variable<int>(conversationId)],
        )
        .get();

    final media = {for (final c in GalleryCategory.values) c: 0};
    var missing = 0;
    var omitted = 0;
    for (final row in rows) {
      final count = row.read<int>('c');
      final availability = row.read<int>('availability');
      if (availability == Availability.available.index) {
        final index = row.read<int>('media_type');
        final kind = index >= 0 && index < MediaKind.values.length
            ? MediaKind.values[index]
            : MediaKind.other;
        final category = GalleryCategory.of(kind);
        media[category] = media[category]! + count;
      } else if (availability == Availability.missing.index) {
        missing += count;
      } else if (availability == Availability.omitted.index) {
        omitted += count;
      }
    }

    final bookmarkRow = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM bookmarks WHERE conversation_id = ?',
          variables: [Variable<int>(conversationId)],
        )
        .getSingle();

    return ConversationStats(
      mediaCounts: media,
      missingMedia: missing,
      omittedMedia: omitted,
      bookmarks: bookmarkRow.read<int>('c'),
    );
  }
}
