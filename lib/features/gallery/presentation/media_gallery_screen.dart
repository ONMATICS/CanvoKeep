import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../../data/db/enums.dart';
import '../../conversation/application/conversation_providers.dart';
import '../../conversation/application/thumbnail_service.dart';
import '../../conversation/presentation/image_viewer_screen.dart';
import '../../media/application/media_providers.dart';
import '../../media/application/media_resolver.dart';
import '../../media/presentation/audio_message_view.dart';
import '../../media/presentation/contact_sheet.dart';
import '../../media/presentation/file_attachment_tile.dart';
import '../../media/presentation/video_player_screen.dart';
import '../../search/domain/search_formatters.dart';
import '../application/gallery_controller.dart';
import '../domain/gallery_models.dart';

class MediaGalleryScreen extends ConsumerStatefulWidget {
  const MediaGalleryScreen({
    super.key,
    required this.conversationId,
    this.initialCategory,
    this.returnResult = false,
  });

  final int conversationId;
  final GalleryCategory? initialCategory;
  final bool returnResult;

  @override
  ConsumerState<MediaGalleryScreen> createState() => _MediaGalleryScreenState();
}

class _MediaGalleryScreenState extends ConsumerState<MediaGalleryScreen> {
  GalleryCategory? _category;

  void _showInChat(GalleryItem item) {
    if (widget.returnResult) {
      context.pop(item.messageId);
    } else {
      context.push('/chat/${item.conversationId}?m=${item.messageId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = ref.watch(galleryCountsProvider(widget.conversationId));
    ref.listen(audioPlaybackProvider, (_, __) {});

    return Scaffold(
      appBar: AppBar(title: const Text('Media')),
      body: counts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Couldn’t load media')),
        data: (map) {
          final total = map.values.fold<int>(0, (a, b) => a + b);
          if (total == 0) return const _EmptyGallery();

          final selected =
              _category ??
              (widget.initialCategory != null &&
                      (map[widget.initialCategory] ?? 0) > 0
                  ? widget.initialCategory!
                  : GalleryCategory.values.firstWhere(
                      (c) => (map[c] ?? 0) > 0,
                    ));

          return Column(
            children: [
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  children: [
                    for (final category in GalleryCategory.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text('${category.label} ${map[category]}'),
                          selected: category == selected,
                          onSelected: (map[category] ?? 0) == 0
                              ? null
                              : (_) => setState(() => _category = category),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _CategoryView(
                  key: ValueKey(selected),
                  conversationId: widget.conversationId,
                  category: selected,
                  onShowInChat: _showInChat,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryView extends ConsumerStatefulWidget {
  const _CategoryView({
    super.key,
    required this.conversationId,
    required this.category,
    required this.onShowInChat,
  });

  final int conversationId;
  final GalleryCategory category;
  final ValueChanged<GalleryItem> onShowInChat;

  @override
  ConsumerState<_CategoryView> createState() => _CategoryViewState();
}

class _CategoryViewState extends ConsumerState<_CategoryView> {
  final ScrollController _scroll = ScrollController();

  GalleryKey get _key =>
      (conversationId: widget.conversationId, category: widget.category);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 800) {
        ref.read(galleryControllerProvider(_key).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(GalleryItem item) async {
    final resolution = ref
        .read(mediaResolverProvider)
        .resolve(item.toAttachment());
    final messenger = ScaffoldMessenger.of(context);
    if (!resolution.isOk) {
      messenger.showSnackBar(
        SnackBar(content: Text(mediaProblemMessage(resolution.problem!))),
      );
      return;
    }
    final file = resolution.file!;

    switch (item.kind) {
      case MediaKind.image:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ImageViewerScreen(file: file, title: item.filename),
          ),
        );
      case MediaKind.video:
        ref.read(audioPlaybackProvider.notifier).stop();
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => VideoPlayerScreen(file: file, title: item.filename),
          ),
        );
      case MediaKind.contact:
        await showContactSheet(
          context,
          file: file,
          attachment: item.toAttachment(),
        );
      case MediaKind.audio:
        break;
      case MediaKind.document:
      case MediaKind.other:
        await openAttachmentExternally(context, ref, item.toAttachment());
    }
  }

  Future<void> _details(GalleryItem item) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                item.filename,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  '${formatShortDate(item.sentAt)}, ${formatClock(item.sentAt)}',
                  if (item.sender != null) item.sender!,
                  formatFileSize(item.sizeBytes),
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Show in chat'),
              onTap: () => Navigator.pop(context, 'chat'),
            ),
          ],
        ),
      ),
    );
    if (action == 'chat') widget.onShowInChat(item);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(galleryControllerProvider(_key));

    return state.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(galleryControllerProvider(_key)),
          child: const Text('Couldn’t load media. Try again'),
        ),
      ),
      data: (data) {
        final isGrid =
            widget.category == GalleryCategory.photos ||
            widget.category == GalleryCategory.videos;
        final Widget? loader;
        if (data.loadingMoreFailed) {
          loader = Padding(
            padding: const EdgeInsets.all(8),
            child: Center(
              child: TextButton(
                onPressed: () => ref
                    .read(galleryControllerProvider(_key).notifier)
                    .loadMore(),
                child: const Text('Couldn’t load more. Tap to retry'),
              ),
            ),
          );
        } else if (data.hasMore) {
          loader = const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        } else {
          loader = null;
        }

        if (isGrid) {
          return CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(2),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: data.items.length,
                  itemBuilder: (context, index) {
                    final item = data.items[index];
                    return _GridTile(
                      key: ValueKey(item.attachmentId),
                      item: item,
                      onTap: () => _open(item),
                      onLongPress: () => _details(item),
                    );
                  },
                ),
              ),
              if (loader != null) SliverToBoxAdapter(child: loader),
            ],
          );
        }

        return ListView.separated(
          controller: _scroll,
          itemCount: data.items.length + (loader != null ? 1 : 0),
          separatorBuilder: (_, __) => const Divider(indent: 16),
          itemBuilder: (context, index) {
            if (index == data.items.length) return loader!;
            final item = data.items[index];
            return _ListRow(
              key: ValueKey(item.attachmentId),
              item: item,
              onTap: item.kind == MediaKind.audio ? null : () => _open(item),
              onShowInChat: () => widget.onShowInChat(item),
            );
          },
        );
      },
    );
  }
}

class _GridTile extends ConsumerStatefulWidget {
  const _GridTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });

  final GalleryItem item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  ConsumerState<_GridTile> createState() => _GridTileState();
}

class _GridTileState extends ConsumerState<_GridTile> {
  late final Future<ThumbnailResult> _thumbnail =
      widget.item.kind == MediaKind.video
      ? ref
            .read(videoThumbnailServiceProvider)
            .ensure(widget.item.conversationId, widget.item.toAttachment())
      : ref
            .read(thumbnailServiceProvider)
            .ensure(widget.item.conversationId, widget.item.toAttachment());

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isVideo = widget.item.kind == MediaKind.video;

    return GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FutureBuilder<ThumbnailResult>(
            future: _thumbnail,
            builder: (context, snapshot) {
              final result = snapshot.data;
              final File? file = result?.status == ThumbnailStatus.ready
                  ? result!.file
                  : null;
              if (file == null) {
                return ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: result == null
                      ? null
                      : Icon(
                          Icons.broken_image_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                );
              }
              return Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: 300,
                gaplessPlayback: true,
              );
            },
          ),
          if (isVideo)
            const Center(
              child: Icon(
                Icons.play_circle_fill,
                color: Colors.white70,
                size: 36,
              ),
            ),
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                formatShortDate(widget.item.sentAt),
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.onShowInChat,
  });

  final GalleryItem item;
  final VoidCallback? onTap;
  final VoidCallback onShowInChat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = [
      '${formatShortDate(item.sentAt)}, ${formatClock(item.sentAt)}',
      formatFileSize(item.sizeBytes),
    ].where((s) => s.isNotEmpty).join(' · ');
    final isAudio = item.kind == MediaKind.audio;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isAudio) ...[
                    Row(
                      children: [
                        Icon(_icon(item.kind), color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.filename,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 36, top: 2),
                      child: Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ] else ...[
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AudioMessageView(
                      conversationId: item.conversationId,
                      attachment: item.toAttachment(),
                    ),
                  ],
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (_) => onShowInChat(),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'chat', child: Text('Show in chat')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static IconData _icon(MediaKind kind) {
    switch (kind) {
      case MediaKind.document:
        return Icons.description_outlined;
      case MediaKind.contact:
        return Icons.person_outline;
      case MediaKind.audio:
        return Icons.mic_none_rounded;
      case MediaKind.image:
        return Icons.image_outlined;
      case MediaKind.video:
        return Icons.videocam_outlined;
      case MediaKind.other:
        return Icons.attach_file;
    }
  }
}

class _EmptyGallery extends StatelessWidget {
  const _EmptyGallery();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.perm_media_outlined,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('No media in this chat', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Photos, videos, audio and documents from the export will appear here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
