import '../../../data/db/enums.dart';

class BookmarkRecord {
  const BookmarkRecord({required this.id, required this.messageId, this.note});

  final int id;
  final int messageId;
  final String? note;
}

class BookmarkItem {
  const BookmarkItem({
    required this.bookmarkId,
    required this.conversationId,
    required this.conversationTitle,
    required this.messageId,
    required this.sentAt,
    required this.createdAt,
    required this.preview,
    required this.kind,
    this.sender,
    this.note,
    this.mediaKind,
  });

  final int bookmarkId;
  final int conversationId;
  final String conversationTitle;
  final int messageId;
  final String? sender;
  final DateTime sentAt;
  final DateTime createdAt;
  final String preview;
  final MessageKind kind;
  final MediaKind? mediaKind;
  final String? note;
}
