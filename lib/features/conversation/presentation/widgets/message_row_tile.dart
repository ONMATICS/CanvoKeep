import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/chat_formatters.dart';
import '../../../../data/db/enums.dart';
import '../../application/conversation_view.dart';
import '../../../appearance/application/appearance_providers.dart';
import '../../../appearance/domain/bubble_visuals.dart';
import '../../../appearance/domain/chat_palette.dart';
import '../../../appearance/domain/conversation_appearance.dart';
import '../../../bookmarks/application/bookmark_providers.dart';
import '../../../bookmarks/presentation/message_actions_sheet.dart';
import '../../../settings/application/settings_providers.dart';
import 'message_bubble.dart';

class MessageRowTile extends ConsumerWidget {
  const MessageRowTile({
    super.key,
    required this.row,
    required this.ownerSender,
    required this.isNewest,
    required this.isOldest,
    this.isGroupConversation = false,
    this.highlighted = false,
  });

  final MessageRow row;
  final String? ownerSender;
  final bool isNewest;
  final bool isOldest;
  final bool isGroupConversation;
  final bool highlighted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = row.message;
    final bookmarked = ref.watch(
      bookmarkedIdsProvider(message.conversationId)
          .select((ids) => ids.valueOrNull?.contains(message.id) ?? false),
    );
    final isOwn = ownerSender != null && message.sender == ownerSender;
    final appearance = ref.watch(
      conversationAppearanceProvider(message.conversationId)
          .select((a) => a.valueOrNull ?? const ConversationAppearance()),
    );
    final (shape, textSize) = ref.watch(
      appSettingsProvider.select((s) => (s.bubbleShape, s.textSize)),
    );
    final visuals = BubbleVisuals.resolve(
      colors: resolveChatColors(appearance, Theme.of(context).colorScheme),
      isOwn: isOwn,
      shape: shape,
      textSize: textSize,
    );
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, isOldest ? 8 : 0, 12, isNewest ? 12 : 0),
      child: Column(
        children: [
          if (row.showDate) _DateChip(date: message.sentAt),
          Padding(
            padding: EdgeInsets.only(top: row.startsGroup ? 8 : 2),
            child: message.kind == MessageKind.system
                ? _SystemMessage(text: message.body)
                : MessageBubble(
                    row: row,
                    isOwn: isOwn,
                    maxWidth: maxWidth,
                    showSenderName: isGroupConversation,
                    highlighted: highlighted,
                    bookmarked: bookmarked,
                    visuals: visuals,
                    onLongPress: () =>
                        showMessageActions(context, ref, message),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          formatDateDivider(date),
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _SystemMessage extends StatelessWidget {
  const _SystemMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withAlpha(200),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
