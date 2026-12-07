import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../db/enums.dart';

class ReadingProgressRepository {
  ReadingProgressRepository(this._db);

  final AppDatabase _db;

  Stream<Map<int, double>> watchAll() {
    return _db
        .customSelect(
          '''
SELECT rp.conversation_id AS cid, m.seq AS seq, c.message_count AS total
FROM reading_positions rp
JOIN messages m ON m.id = rp.last_read_message_id
JOIN conversations c ON c.id = rp.conversation_id
WHERE c.import_status = ${ImportStatus.complete.index} AND c.message_count > 0
''',
          readsFrom: {_db.readingPositions, _db.conversations},
        )
        .watch()
        .map((rows) {
          final result = <int, double>{};
          for (final r in rows) {
            final total = r.read<int>('total');
            final progress = (r.read<int>('seq') + 1) / total;
            result[r.read<int>('cid')] = progress.clamp(0.0, 1.0);
          }
          return result;
        })
        .distinct(mapEquals);
  }
}
