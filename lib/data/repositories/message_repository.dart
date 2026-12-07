import 'package:drift/drift.dart';

import '../../features/conversation/domain/chat_message.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

class MessageRepository {
  MessageRepository(this._db);

  final AppDatabase _db;

  Future<MessagePage> latest(int conversationId, {int limit = 50}) =>
      _before(conversationId, null, limit);

  Future<MessagePage> pageBefore(int conversationId, MessageCursor cursor, {int limit = 50}) =>
      _before(conversationId, cursor, limit);

  Future<MessagePage> pageAfter(int conversationId, MessageCursor cursor, {int limit = 50}) async {
    final m = _db.messages;
    final rows = await _fetch(
      m.conversationId.equals(conversationId) &
          m.sentAt.isBiggerOrEqualValue(cursor.sentAt) &
          (m.sentAt.isBiggerThanValue(cursor.sentAt) | m.seq.isBiggerThanValue(cursor.seq)),
      OrderingMode.asc,
      limit + 1,
    );
    final hasMore = rows.length > limit;
    return MessagePage(
      items: hasMore ? rows.sublist(0, limit) : rows,
      hasMore: hasMore,
      boundary: hasMore ? rows.last : null,
    );
  }

  Future<ChatMessage?> byId(int conversationId, int messageId) async {
    final m = _db.messages;
    final rows = await _fetch(
      m.conversationId.equals(conversationId) & m.id.equals(messageId),
      OrderingMode.asc,
      1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<MessageWindow?> windowAround(
    int conversationId,
    int messageId, {
    int before = 40,
    int after = 100,
  }) async {
    final anchor = await byId(conversationId, messageId);
    if (anchor == null) return null;
    final older = await _before(conversationId, anchor.cursor, before);
    final newer = await pageAfter(conversationId, anchor.cursor, limit: after);
    return MessageWindow(older: older, anchor: anchor, newer: newer);
  }

  Future<void> setThumbnailPath(int attachmentId, String relativePath) async {
    await (_db.update(_db.mediaAttachments)..where((a) => a.id.equals(attachmentId))).write(
      MediaAttachmentsCompanion(thumbnailPath: Value(relativePath)),
    );
  }

  Future<MessagePage> _before(int conversationId, MessageCursor? cursor, int limit) async {
    final m = _db.messages;
    Expression<bool> where = m.conversationId.equals(conversationId);
    if (cursor != null) {
      where = where &
          m.sentAt.isSmallerOrEqualValue(cursor.sentAt) &
          (m.sentAt.isSmallerThanValue(cursor.sentAt) | m.seq.isSmallerThanValue(cursor.seq));
    }
    final rows = await _fetch(where, OrderingMode.desc, limit + 1);
    final hasMore = rows.length > limit;
    final taken = hasMore ? rows.sublist(0, limit) : rows;
    return MessagePage(
      items: taken.reversed.toList(growable: false),
      hasMore: hasMore,
      boundary: hasMore ? rows.last : null,
    );
  }

  Future<List<ChatMessage>> _fetch(Expression<bool> where, OrderingMode mode, int limit) async {
    final m = _db.messages;
    final query = _db.select(m).join([
      leftOuterJoin(_db.mediaAttachments, _db.mediaAttachments.messageId.equalsExp(m.id)),
    ])
      ..where(where)
      ..orderBy([
        OrderingTerm(expression: m.sentAt, mode: mode),
        OrderingTerm(expression: m.seq, mode: mode),
      ])
      ..limit(limit);
    final rows = await query.get();
    return rows.map(_map).toList(growable: false);
  }

  ChatMessage _map(TypedResult row) {
    final message = row.readTable(_db.messages);
    final media = row.readTableOrNull(_db.mediaAttachments);
    return ChatMessage(
      id: message.id,
      conversationId: message.conversationId,
      seq: message.seq,
      sentAt: message.sentAt.toUtc(),
      sender: message.sender,
      body: message.body,
      kind: _enum(MessageKind.values, message.type, MessageKind.text),
      attachment: media == null
          ? null
          : ChatAttachment(
              id: media.id,
              originalFilename: media.originalFilename,
              kind: _enum(MediaKind.values, media.mediaType, MediaKind.other),
              availability: _enum(Availability.values, media.availability, Availability.missing),
              localPath: media.localPath,
              thumbnailPath: media.thumbnailPath,
              sizeBytes: media.sizeBytes,
            ),
    );
  }

  static T _enum<T>(List<T> values, int index, T fallback) =>
      (index >= 0 && index < values.length) ? values[index] : fallback;
}
