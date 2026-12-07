import '../../../data/db/enums.dart';

enum AttachmentFilter { any, image, video, audio, document }

class SearchFilters {
  const SearchFilters({this.conversationId, this.sender, this.from, this.to, this.attachment});

  final int? conversationId;
  final String? sender;
  final DateTime? from;
  final DateTime? to;
  final AttachmentFilter? attachment;

  bool get isEmpty =>
      conversationId == null && sender == null && from == null && to == null && attachment == null;

  SearchFilters withConversation(int? id) => SearchFilters(
        conversationId: id,
        sender: id == conversationId ? sender : null,
        from: from,
        to: to,
        attachment: attachment,
      );

  SearchFilters withSender(String? value) => SearchFilters(
        conversationId: conversationId,
        sender: value,
        from: from,
        to: to,
        attachment: attachment,
      );

  SearchFilters withDates(DateTime? start, DateTime? end) => SearchFilters(
        conversationId: conversationId,
        sender: sender,
        from: start,
        to: end,
        attachment: attachment,
      );

  SearchFilters withAttachment(AttachmentFilter? value) => SearchFilters(
        conversationId: conversationId,
        sender: sender,
        from: from,
        to: to,
        attachment: value,
      );

  @override
  bool operator ==(Object other) =>
      other is SearchFilters &&
      other.conversationId == conversationId &&
      other.sender == sender &&
      other.from == from &&
      other.to == to &&
      other.attachment == attachment;

  @override
  int get hashCode => Object.hash(conversationId, sender, from, to, attachment);
}

class SearchHit {
  const SearchHit({
    required this.messageId,
    required this.conversationId,
    required this.conversationTitle,
    required this.sentAt,
    required this.body,
    required this.kind,
    this.sender,
    this.mediaKind,
  });

  final int messageId;
  final int conversationId;
  final String conversationTitle;
  final String? sender;
  final DateTime sentAt;
  final String body;
  final MessageKind kind;
  final MediaKind? mediaKind;
}

class SearchPage {
  const SearchPage({required this.hits, required this.hasMore, this.nextCursor});

  final List<SearchHit> hits;
  final bool hasMore;
  final int? nextCursor;

  static const empty = SearchPage(hits: [], hasMore: false);
}
