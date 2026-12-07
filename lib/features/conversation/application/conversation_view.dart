import '../../../data/db/enums.dart';
import '../domain/chat_message.dart';

class MessageRow {
  const MessageRow({
    required this.message,
    required this.showDate,
    required this.startsGroup,
  });

  final ChatMessage message;
  final bool showDate;
  final bool startsGroup;

  factory MessageRow.of(ChatMessage message, ChatMessage? previous) {
    final p = previous;
    final showDate = p == null || !_sameDay(p.sentAt, message.sentAt);
    final startsGroup =
        p == null ||
        showDate ||
        p.kind == MessageKind.system ||
        message.kind == MessageKind.system ||
        p.sender != message.sender;
    return MessageRow(
      message: message,
      showDate: showDate,
      startsGroup: startsGroup,
    );
  }

  static List<MessageRow> build(
    List<ChatMessage> messages,
    ChatMessage? previous,
  ) {
    final rows = <MessageRow>[];
    ChatMessage? prev = previous;
    for (final message in messages) {
      rows.add(MessageRow.of(message, prev));
      prev = message;
    }
    return rows;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class ConversationView {
  const ConversationView({
    required this.rows,
    required this.centerIndex,
    required this.anchored,
    required this.hasOlder,
    required this.hasNewer,
    this.loadingOlder = false,
    this.loadingNewer = false,
    this.generation = 0,
    this.anchorFraction = 0.0,
  });

  final List<MessageRow> rows;
  final int centerIndex;
  final bool anchored;
  final bool hasOlder;
  final bool hasNewer;
  final bool loadingOlder;
  final bool loadingNewer;
  final int generation;
  final double anchorFraction;

  ConversationView copyWith({
    List<MessageRow>? rows,
    int? centerIndex,
    bool? hasOlder,
    bool? hasNewer,
    bool? loadingOlder,
    bool? loadingNewer,
  }) {
    return ConversationView(
      rows: rows ?? this.rows,
      centerIndex: centerIndex ?? this.centerIndex,
      anchored: anchored,
      hasOlder: hasOlder ?? this.hasOlder,
      hasNewer: hasNewer ?? this.hasNewer,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      loadingNewer: loadingNewer ?? this.loadingNewer,
      generation: generation,
      anchorFraction: anchorFraction,
    );
  }
}
