import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/chat_date_labels.dart';
import '../../../../core/utils/chat_formatters.dart';
import '../../../avatars/presentation/conversation_avatar.dart';
import '../../application/reading_progress_provider.dart';
import '../../domain/chat_list_item.dart';
import 'chat_preview_line.dart';

class ChatListTile extends ConsumerWidget {
  const ChatListTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });

  final ChatListItem item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      readingProgressProvider.select((m) => m.valueOrNull?[item.id]),
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meta = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            ConversationAvatar(conversationId: item.id, name: item.title),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(formatChatTileDate(item.lastMessageAt), style: meta),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: ChatPreviewLine(preview: item.preview)),
                      const SizedBox(width: 8),
                      Semantics(
                        label: '${formatCount(item.messageCount)} messages',
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: ExcludeSemantics(
                            child: Text(
                              formatCompactCount(item.messageCount),
                              style: meta,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (progress != null && progress > 0 && progress < 0.98)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        label:
                            'Reading position ${(progress * 100).round()} percent',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 2,
                            backgroundColor: scheme.outlineVariant.withAlpha(
                              90,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
