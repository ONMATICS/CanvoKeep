import '../../../data/db/enums.dart';

class MessageCursor {
  const MessageCursor(this.sentAt, this.seq);

  final DateTime sentAt;
  final int seq;
}

class ChatAttachment {
  const ChatAttachment({
    required this.id,
    required this.originalFilename,
    required this.kind,
    required this.availability,
    this.localPath,
    this.thumbnailPath,
    this.sizeBytes,
  });

  final int id;
  final String originalFilename;
  final MediaKind kind;
  final Availability availability;
  final String? localPath;
  final String? thumbnailPath;
  final int? sizeBytes;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.seq,
    required this.sentAt,
    required this.kind,
    required this.body,
    this.sender,
    this.attachment,
  });

  final int id;
  final int conversationId;
  final int seq;
  final DateTime sentAt;
  final MessageKind kind;
  final String body;
  final String? sender;
  final ChatAttachment? attachment;

  MessageCursor get cursor => MessageCursor(sentAt, seq);
}

class MessagePage {
  const MessagePage({required this.items, required this.hasMore, this.boundary});

  final List<ChatMessage> items;
  final bool hasMore;
  final ChatMessage? boundary;
}

class MessageWindow {
  const MessageWindow({required this.older, required this.anchor, required this.newer});

  final MessagePage older;
  final ChatMessage anchor;
  final MessagePage newer;
}
