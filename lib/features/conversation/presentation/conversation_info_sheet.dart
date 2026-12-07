import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/chat_formatters.dart';
import '../application/conversation_providers.dart';
import '../domain/conversation_details.dart';

Future<void> showConversationInfo(BuildContext context, int conversationId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.85,
    ),
    builder: (_) => ConversationInfoSheet(conversationId: conversationId),
  );
}

class ConversationInfoSheet extends ConsumerWidget {
  const ConversationInfoSheet({super.key, required this.conversationId});

  final int conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(conversationDetailsProvider(conversationId));
    final senders = ref.watch(conversationSendersProvider(conversationId));
    final owner = ref
        .watch(conversationOwnerProvider(conversationId))
        .valueOrNull;
    final theme = Theme.of(context);

    return SafeArea(
      child: details.when(
        loading: () => const SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => const SizedBox(
          height: 160,
          child: Center(child: Text('Couldn’t load details')),
        ),
        data: (d) {
          if (d == null) {
            return const SizedBox(
              height: 160,
              child: Center(child: Text('This chat no longer exists')),
            );
          }
          final senderList = senders.valueOrNull ?? const <SenderCount>[];

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(d.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              _Row('Messages', formatCount(d.messageCount)),
              if (d.firstMessageAt != null)
                _Row('First message', formatFullDate(d.firstMessageAt!)),
              if (d.lastMessageAt != null)
                _Row('Last message', formatFullDate(d.lastMessageAt!)),
              _Row('Media files available', formatCount(d.availableMedia)),
              if (d.missingMedia > 0)
                _Row('Attachments missing', formatCount(d.missingMedia)),
              if (d.omittedMedia > 0)
                _Row('Media omitted by WhatsApp', formatCount(d.omittedMedia)),
              _Row('Imported', formatFullDate(d.importedAt.toLocal())),
              if (senderList.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Your messages', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'WhatsApp exports don’t say who you are. Pick your name to show your messages on the right.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                for (final s in senderList)
                  _SenderTile(
                    label: s.sender,
                    detail: '${formatCount(s.count)} messages',
                    selected: owner == s.sender,
                    onTap: () => ref
                        .read(conversationDetailsRepositoryProvider)
                        .setOwner(conversationId, s.sender),
                  ),
                _SenderTile(
                  label: 'Not set',
                  selected: owner == null,
                  onTap: () => ref
                      .read(conversationDetailsRepositoryProvider)
                      .setOwner(conversationId, null),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _SenderTile extends StatelessWidget {
  const _SenderTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final String label;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: detail == null ? null : Text(detail!),
      trailing: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
        color: selected ? scheme.primary : scheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
