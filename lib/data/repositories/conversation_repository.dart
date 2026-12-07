import 'package:drift/drift.dart';

import '../../features/chats/domain/chat_list_item.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

class ConversationRepository {
  ConversationRepository(this._db);

  final AppDatabase _db;

  Stream<List<ChatListItem>> watchChats({String query = ''}) {
    final trimmed = query.trim();
    final variables = <Variable>[Variable<int>(ImportStatus.complete.index)];
    final filter = StringBuffer();
    if (trimmed.isNotEmpty) {
      filter.write(r" AND COALESCE(NULLIF(c.display_name, ''), c.original_name) LIKE ? ESCAPE '\'");
      variables.add(Variable<String>('%${_escapeLike(trimmed)}%'));
    }

    final sql = '''
SELECT c.id AS id, c.original_name AS original_name, c.display_name AS display_name,
       c.message_count AS message_count, c.last_message_at AS last_message_at,
       m.sender AS sender, m.type AS type, substr(m.body, 1, 200) AS body,
       (SELECT a.media_type FROM media_attachments a WHERE a.message_id = m.id ORDER BY a.id LIMIT 1) AS media_type
FROM conversations c
LEFT JOIN messages m ON m.id = (
  SELECT id FROM messages WHERE conversation_id = c.id ORDER BY seq DESC LIMIT 1)
WHERE c.import_status = ?$filter
ORDER BY c.last_message_at DESC, c.id DESC
''';

    return _db
        .customSelect(sql, variables: variables, readsFrom: {_db.conversations})
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  Future<void> rename(int conversationId, String name) async {
    final trimmed = name.trim();
    await (_db.update(_db.conversations)..where((c) => c.id.equals(conversationId))).write(
      ConversationsCompanion(displayName: Value(trimmed.isEmpty ? null : trimmed)),
    );
  }

  Future<String?> titleOf(int conversationId) async {
    final row = await (_db.select(_db.conversations)..where((c) => c.id.equals(conversationId)))
        .getSingleOrNull();
    if (row == null) return null;
    final custom = row.displayName?.trim();
    return (custom != null && custom.isNotEmpty) ? custom : row.originalName;
  }

  ChatListItem _mapRow(QueryRow row) {
    final display = row.readNullable<String>('display_name')?.trim();
    final title = (display != null && display.isNotEmpty) ? display : row.read<String>('original_name');
    final typeIndex = row.readNullable<int>('type');
    final mediaIndex = row.readNullable<int>('media_type');
    final seconds = row.readNullable<int>('last_message_at');
    final body = (row.readNullable<String>('body') ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

    return ChatListItem(
      id: row.read<int>('id'),
      title: title,
      messageCount: row.read<int>('message_count'),
      lastMessageAt: seconds == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
      preview: ChatPreview(
        kind: typeIndex == null ? MessageKind.text : MessageKind.values[typeIndex],
        text: body,
        sender: row.readNullable<String>('sender'),
        mediaKind: mediaIndex == null ? null : MediaKind.values[mediaIndex],
      ),
    );
  }

  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
