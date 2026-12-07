import 'package:drift/drift.dart';

import '../../features/bookmarks/domain/bookmark_models.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

const maxBookmarkNoteLength = 200;

class BookmarkRepository {
  BookmarkRepository(this._db);

  final AppDatabase _db;

  Future<bool> add(int messageId, {String? note}) {
    return _db.transaction(() async {
      final existing = await _find(messageId);
      if (existing != null) return false;

      final message = await (_db.select(_db.messages)..where((m) => m.id.equals(messageId)))
          .getSingleOrNull();
      if (message == null) return false;

      await _db.into(_db.bookmarks).insert(
            BookmarksCompanion.insert(
              conversationId: message.conversationId,
              messageId: messageId,
              createdAt: DateTime.now().toUtc(),
              note: Value(_cleanNote(note)),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return true;
    });
  }

  Future<bool> remove(int messageId) async {
    final removed =
        await (_db.delete(_db.bookmarks)..where((b) => b.messageId.equals(messageId))).go();
    return removed > 0;
  }

  Future<bool> setNote(int messageId, String? note) async {
    final updated =
        await (_db.update(_db.bookmarks)..where((b) => b.messageId.equals(messageId))).write(
      BookmarksCompanion(note: Value(_cleanNote(note))),
    );
    return updated > 0;
  }

  Future<BookmarkRecord?> find(int messageId) => _find(messageId);

  Stream<Set<int>> watchIds(int conversationId) {
    return (_db.select(_db.bookmarks)..where((b) => b.conversationId.equals(conversationId)))
        .watch()
        .map((rows) => {for (final r in rows) r.messageId});
  }

  Stream<List<BookmarkItem>> watchList({
    String query = '',
    int? conversationId,
    int limit = 50,
  }) {
    final variables = <Variable>[];
    final sql = StringBuffer('''
SELECT b.id AS bookmark_id, b.conversation_id AS conversation_id, b.message_id AS message_id,
       b.note AS note, b.created_at AS created_at,
       m.sender AS sender, m.sent_at AS sent_at, m.type AS type, substr(m.body, 1, 400) AS body,
       c.original_name AS original_name, c.display_name AS display_name,
       (SELECT a.media_type FROM media_attachments a WHERE a.message_id = m.id ORDER BY a.id LIMIT 1) AS media_type
FROM bookmarks b
JOIN messages m ON m.id = b.message_id
JOIN conversations c ON c.id = b.conversation_id
WHERE 1 = 1
''');
    if (conversationId != null) {
      sql.write('AND b.conversation_id = ? ');
      variables.add(Variable<int>(conversationId));
    }
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final pattern = '%${_escapeLike(trimmed)}%';
      sql.write(r"""AND (b.note LIKE ? ESCAPE '\' OR m.body LIKE ? ESCAPE '\' OR m.sender LIKE ? ESCAPE '\'
 OR c.original_name LIKE ? ESCAPE '\' OR c.display_name LIKE ? ESCAPE '\') """);
      variables.addAll(List.generate(5, (_) => Variable<String>(pattern)));
    }
    sql.write('ORDER BY b.id DESC LIMIT ?');
    variables.add(Variable<int>(limit));

    return _db
        .customSelect(
          sql.toString(),
          variables: variables,
          readsFrom: {_db.bookmarks, _db.conversations},
        )
        .watch()
        .map((rows) => rows.map(_mapItem).toList(growable: false));
  }

  Future<BookmarkRecord?> _find(int messageId) async {
    final row = await (_db.select(_db.bookmarks)..where((b) => b.messageId.equals(messageId)))
        .getSingleOrNull();
    return row == null
        ? null
        : BookmarkRecord(id: row.id, messageId: row.messageId, note: row.note);
  }

  BookmarkItem _mapItem(QueryRow row) {
    final display = row.readNullable<String>('display_name')?.trim();
    final title =
        (display != null && display.isNotEmpty) ? display : row.read<String>('original_name');
    final typeIndex = row.read<int>('type');
    final mediaIndex = row.readNullable<int>('media_type');
    final body = (row.readNullable<String>('body') ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

    return BookmarkItem(
      bookmarkId: row.read<int>('bookmark_id'),
      conversationId: row.read<int>('conversation_id'),
      conversationTitle: title,
      messageId: row.read<int>('message_id'),
      sender: row.readNullable<String>('sender'),
      sentAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('sent_at') * 1000, isUtc: true),
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at') * 1000, isUtc: true),
      preview: body,
      kind: typeIndex >= 0 && typeIndex < MessageKind.values.length
          ? MessageKind.values[typeIndex]
          : MessageKind.text,
      mediaKind: mediaIndex != null && mediaIndex >= 0 && mediaIndex < MediaKind.values.length
          ? MediaKind.values[mediaIndex]
          : null,
      note: row.readNullable<String>('note'),
    );
  }

  static String? _cleanNote(String? note) {
    final trimmed = note?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.length > maxBookmarkNoteLength
        ? trimmed.substring(0, maxBookmarkNoteLength)
        : trimmed;
  }

  static String _escapeLike(String input) =>
      input.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
}
