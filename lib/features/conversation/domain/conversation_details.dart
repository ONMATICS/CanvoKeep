class SenderCount {
  const SenderCount(this.sender, this.count);

  final String sender;
  final int count;
}

class ConversationDetails {
  const ConversationDetails({
    required this.id,
    required this.title,
    required this.originalName,
    required this.importedAt,
    required this.messageCount,
    required this.availableMedia,
    required this.missingMedia,
    required this.omittedMedia,
    this.firstMessageAt,
    this.lastMessageAt,
    this.ownerSender,
    this.isGroup = false,
  });

  final int id;
  final String title;
  final String originalName;
  final DateTime importedAt;
  final int messageCount;
  final DateTime? firstMessageAt;
  final DateTime? lastMessageAt;
  final int availableMedia;
  final int missingMedia;
  final int omittedMedia;
  final String? ownerSender;
  final bool isGroup;
}
