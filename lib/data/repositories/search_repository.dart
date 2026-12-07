import 'package:drift/drift.dart';

import '../../features/search/domain/search_models.dart';
import '../../features/search/domain/search_query_parser.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

class SearchRepository {
  SearchRepository(this._db);

  final AppDatabase _db;

  Future<SearchPage> search(
    String text,
    SearchFilters filters, {
    int? beforeId,
    int limit = 30,
  }) async {
    final parsed = parseSearchText(text);
    if (parsed.isEmpty && filters.isEmpty) return SearchPage.empty;

    final usesFts = parsed.ftsExpression != null;
    final idColumn = usesFts ? 'messages_fts.rowid' : 'm.id';
    final variables = <Variable>[];
    final sql = StringBuffer('''
SELECT m.id AS id, m.conversation_id AS conversation_id, m.sender AS sender,
       m.sent_at AS sent_at, m.type AS type, substr(m.body, 1, 1500) AS body,
       c.original_name AS original_name, c.display_name AS display_name,
       (SELECT a.media_type FROM media_attachments a WHERE a.message_id = m.id ORDER BY a.id LIMIT 1) AS media_type
''');
    sql.write(usesFts
        ? 'FROM messages_fts JOIN messages m ON m.id = messages_fts.rowid '
        : 'FROM messages m ');
    sql.write('JOIN conversations c ON c.id = m.conversation_id WHERE c.import_status = ? ');
    variables.add(Variable<int>(ImportStatus.complete.index));

    if (usesFts) {
      sql.write('AND messages_fts MATCH ? ');
      variables.add(Variable<String>(parsed.ftsExpression!));
    }
    if (beforeId != null) {
      sql.write('AND $idColumn < ? ');
      variables.add(Variable<int>(beforeId));
    }
    for (final literal in parsed.literals) {
      sql.write('AND instr(m.body, ?) > 0 ');
      variables.add(Variable<String>(literal));
    }

    final conversationId = filters.conversationId;
    if (conversationId != null) {
      sql.write('AND m.conversation_id = ? ');
      variables.add(Variable<int>(conversationId));
    }
    final sender = filters.sender;
    if (sender != null) {
      sql.write('AND m.sender = ? ');
      variables.add(Variable<String>(sender));
    }
    final from = filters.from;
    if (from != null) {
      sql.write('AND m.sent_at >= ? ');
      variables.add(Variable<int>(_seconds(DateTime.utc(from.year, from.month, from.day))));
    }
    final to = filters.to;
    if (to != null) {
      sql.write('AND m.sent_at < ? ');
      variables.add(Variable<int>(_seconds(DateTime.utc(to.year, to.month, to.day + 1))));
    }

    final attachment = filters.attachment;
    if (attachment == AttachmentFilter.any) {
      sql.write('AND EXISTS (SELECT 1 FROM media_attachments a WHERE a.message_id = m.id) ');
    } else if (attachment != null) {
      sql.write(
        'AND EXISTS (SELECT 1 FROM media_attachments a WHERE a.message_id = m.id AND a.media_type = ?) ',
      );
      variables.add(Variable<int>(_mediaKind(attachment).index));
    }

    sql.write('ORDER BY $idColumn DESC LIMIT ?');
    variables.add(Variable<int>(limit + 1));

    final rows = await _db.customSelect(sql.toString(), variables: variables).get();
    final hasMore = rows.length > limit;
    final hits = rows.take(limit).map(_mapHit).toList(growable: false);
    return SearchPage(
      hits: hits,
      hasMore: hasMore,
      nextCursor: hits.isEmpty ? null : hits.last.messageId,
    );
  }

  SearchHit _mapHit(QueryRow row) {
    final display = row.readNullable<String>('display_name')?.trim();
    final title = (display != null && display.isNotEmpty) ? display : row.read<String>('original_name');
    final typeIndex = row.read<int>('type');
    final mediaIndex = row.readNullable<int>('media_type');

    return SearchHit(
      messageId: row.read<int>('id'),
      conversationId: row.read<int>('conversation_id'),
      conversationTitle: title,
      sender: row.readNullable<String>('sender'),
      sentAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('sent_at') * 1000, isUtc: true),
      body: row.readNullable<String>('body') ?? '',
      kind: typeIndex >= 0 && typeIndex < MessageKind.values.length
          ? MessageKind.values[typeIndex]
          : MessageKind.text,
      mediaKind: mediaIndex != null && mediaIndex >= 0 && mediaIndex < MediaKind.values.length
          ? MediaKind.values[mediaIndex]
          : null,
    );
  }

  static int _seconds(DateTime value) => value.millisecondsSinceEpoch ~/ 1000;

  static MediaKind _mediaKind(AttachmentFilter filter) {
    switch (filter) {
      case AttachmentFilter.image:
        return MediaKind.image;
      case AttachmentFilter.video:
        return MediaKind.video;
      case AttachmentFilter.audio:
        return MediaKind.audio;
      case AttachmentFilter.document:
        return MediaKind.document;
      case AttachmentFilter.any:
        return MediaKind.other;
    }
  }
}
