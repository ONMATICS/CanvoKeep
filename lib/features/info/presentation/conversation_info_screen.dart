import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../avatars/presentation/avatar_picker_sheet.dart';
import '../../avatars/presentation/conversation_avatar.dart';
import '../../chats/application/chats_providers.dart';
import '../../chats/presentation/widgets/chat_dialogs.dart';
import '../../conversation/application/conversation_providers.dart';
import '../../conversation/domain/conversation_details.dart';
import '../../gallery/domain/gallery_models.dart';
import '../../search/domain/search_formatters.dart';
import '../application/info_providers.dart';
import '../domain/conversation_stats.dart';

class ConversationInfoScreen extends ConsumerWidget {
  const ConversationInfoScreen({super.key, required this.conversationId});

  final int conversationId;

  Future<void> _push(BuildContext context, String location) async {
    final result = await context.push<int>(location);
    if (result != null && context.mounted) context.pop(result);
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    ConversationDetails details,
  ) async {
    final actions = ref.read(chatActionsProvider);
    final name = await showRenameDialog(context, details.title);
    if (name == null) return;
    await actions.rename(conversationId, name);
    ref.invalidate(conversationDetailsProvider(conversationId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(conversationDetailsProvider(conversationId));
    final stats = ref.watch(conversationStatsProvider(conversationId));
    final storage = ref.watch(conversationStorageProvider(conversationId));
    final senders =
        ref.watch(conversationSendersProvider(conversationId)).valueOrNull ??
        const <SenderCount>[];
    final owner = ref
        .watch(conversationOwnerProvider(conversationId))
        .valueOrNull;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Chat info')),
      body: details.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Couldn’t load details')),
        data: (d) {
          if (d == null) {
            return const Center(child: Text('This chat no longer exists'));
          }

          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        ConversationAvatar(
                          conversationId: conversationId,
                          name: d.title,
                          radius: 48,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Material(
                            color: scheme.primary,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => showAvatarPicker(
                                context,
                                ref,
                                conversationId,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Icon(
                                  Icons.edit,
                                  size: 16,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: () => _rename(context, ref, d),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                d.title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      'Imported ${formatShortDate(d.importedAt.toLocal())}',
                      style: muted,
                    ),
                  ],
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: const Text('Group conversation'),
                subtitle: const Text(
                  'Show participant names above incoming messages.',
                ),
                value: d.isGroup,
                onChanged: (value) async {
                  await ref
                      .read(conversationDetailsRepositoryProvider)
                      .setIsGroup(conversationId, value);
                  ref.invalidate(conversationDetailsProvider(conversationId));
                },
              ),
              const _SectionTitle('Messages'),
              _InfoRow('Total', formatCount(d.messageCount)),
              if (d.firstMessageAt != null)
                _InfoRow('First message', formatFullDate(d.firstMessageAt!)),
              if (d.lastMessageAt != null)
                _InfoRow('Last message', formatFullDate(d.lastMessageAt!)),
              const SizedBox(height: 12),
              const _SectionTitle('Media'),
              stats.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (_, __) => const _InfoRow('Media', 'Unavailable'),
                data: (s) => _MediaSection(
                  stats: s,
                  onOpen: (category) => _push(
                    context,
                    '/media?c=$conversationId&r=1${category == null ? '' : '&cat=${category.name}'}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const _SectionTitle('Storage on this device'),
              storage.when(
                loading: () =>
                    const _InfoRow('Used by this chat', 'Calculating…'),
                error: (_, __) =>
                    const _InfoRow('Used by this chat', 'Unavailable'),
                data: (s) => Column(
                  children: [
                    _InfoRow(
                      'Used by this chat',
                      formatFileSize(s.total).isEmpty
                          ? '0 B'
                          : formatFileSize(s.total),
                    ),
                    _InfoRow(
                      'Attachments',
                      formatFileSize(s.attachments).isEmpty
                          ? '0 B'
                          : formatFileSize(s.attachments),
                    ),
                    _InfoRow(
                      'Thumbnails',
                      formatFileSize(s.thumbnails).isEmpty
                          ? '0 B'
                          : formatFileSize(s.thumbnails),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const _SectionTitle('Shortcuts'),
              _Shortcut(
                icon: Icons.perm_media_outlined,
                label: 'Media gallery',
                onTap: () => _push(context, '/media?c=$conversationId&r=1'),
              ),
              _Shortcut(
                icon: Icons.bookmarks_outlined,
                label: 'Bookmarked messages',
                trailing: stats.valueOrNull == null
                    ? null
                    : '${stats.valueOrNull!.bookmarks}',
                onTap: () => _push(context, '/bookmarks?c=$conversationId&r=1'),
              ),
              _Shortcut(
                icon: Icons.search,
                label: 'Search in chat',
                onTap: () => _push(context, '/search?c=$conversationId&r=1'),
              ),
              _Shortcut(
                icon: Icons.palette_outlined,
                label: 'Customize chat',
                onTap: () => context.push('/chat/$conversationId/customize'),
              ),
              if (senders.isNotEmpty) ...[
                const SizedBox(height: 12),
                const _SectionTitle('Senders in this export'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    'WhatsApp exports don’t say who you are. Pick your name to show your messages on the right.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final sender in senders)
                  ListTile(
                    dense: true,
                    title: Text(
                      sender.sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${formatCount(sender.count)} messages'),
                    trailing: Icon(
                      owner == sender.sender
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: owner == sender.sender
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    onTap: () => ref
                        .read(conversationDetailsRepositoryProvider)
                        .setOwner(conversationId, sender.sender),
                  ),
                ListTile(
                  dense: true,
                  title: const Text('Not set'),
                  trailing: Icon(
                    owner == null
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: owner == null
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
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

class _MediaSection extends StatelessWidget {
  const _MediaSection({required this.stats, required this.onOpen});

  final ConversationStats stats;
  final ValueChanged<GalleryCategory?> onOpen;

  static const _icons = {
    GalleryCategory.photos: Icons.photo_outlined,
    GalleryCategory.videos: Icons.videocam_outlined,
    GalleryCategory.audio: Icons.mic_none_rounded,
    GalleryCategory.documents: Icons.description_outlined,
    GalleryCategory.other: Icons.attach_file,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      children: [
        _InfoRow('Available attachments', formatCount(stats.availableMedia)),
        for (final category in GalleryCategory.values)
          if ((stats.mediaCounts[category] ?? 0) > 0)
            ListTile(
              dense: true,
              leading: Icon(_icons[category], size: 20),
              title: Text(category.label),
              trailing: Text(
                formatCount(stats.mediaCounts[category]!),
                style: theme.textTheme.bodyMedium,
              ),
              onTap: () => onOpen(category),
            ),
        if (stats.missingMedia > 0 || stats.omittedMedia > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                [
                  if (stats.missingMedia > 0)
                    '${formatCount(stats.missingMedia)} missing from the ZIP',
                  if (stats.omittedMedia > 0)
                    '${formatCount(stats.omittedMedia)} omitted by WhatsApp',
                ].join(' · '),
                style: muted,
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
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

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailing != null)
            Text(trailing!, style: Theme.of(context).textTheme.bodyMedium),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    );
  }
}
