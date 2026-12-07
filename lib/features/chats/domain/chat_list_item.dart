import '../../../data/db/enums.dart';

class ChatPreview {
  const ChatPreview({
    required this.kind,
    required this.text,
    this.sender,
    this.mediaKind,
  });

  final MessageKind kind;
  final String text;
  final String? sender;
  final MediaKind? mediaKind;
}

class ChatListItem {
  const ChatListItem({
    required this.id,
    required this.title,
    required this.messageCount,
    required this.preview,
    this.lastMessageAt,
  });

  final int id;
  final String title;
  final int messageCount;
  final DateTime? lastMessageAt;
  final ChatPreview preview;
}
