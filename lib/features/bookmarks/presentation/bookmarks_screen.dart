import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../../data/db/enums.dart';
import '../../search/domain/search_formatters.dart';
import '../application/bookmark_providers.dart';
import '../domain/bookmark_models.dart';
import 'bookmark_note_dialog.dart';

class BookmarksScreen extends ConsumerStatefulWidget {
  const BookmarksScreen({super.key, this.conversationId, this.returnResult = false});

  final int? conversationId;
  final bool returnResult;

  @override
  ConsumerState<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends ConsumerState<BookmarksScreen> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  late bool _thisChatOnly = widget.conversationId != null;

  int? get _scope => _thisChatOnly ? widget.conversationId : null;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(BookmarkItem item) {
    if (widget.returnResult && widget.conversationId == item.conversationId) {
      context.pop(item.messageId);
    } else {
      context.push('/chat/${item.conversationId}?m=${item.messageId}');
    }
  }

  Future<void> _editNote(BookmarkItem item) async {
    final repository = ref.read(bookmarkRepositoryProvider);
    final note = await showBookmarkNoteDialog(context, initial: item.note);
    if (note != null) await repository.setNote(item.messageId, note);
  }

  Future<void> _remove(BookmarkItem item) async {
    final repository = ref.read(bookmarkRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repository.remove(item.messageId);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Bookmark removed'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repository.add(item.messageId, note: item.note),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    final query = ref.watch(bookmarksQueryProvider(scope));
    final items = ref.watch(bookmarkListProvider(scope));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: _searching
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() => _searching = false);
                  _search.clear();
                  ref.read(bookmarksQueryProvider(scope).notifier).setText('');
                },
              )
            : null,
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search bookmarks', border: InputBorder.none),
                onChanged: ref.read(bookmarksQueryProvider(scope).notifier).setText,
              )
            : const Text('Bookmarks'),
        actions: [
          if (!_searching)
            IconButton(
              tooltip: 'Search bookmarks',
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searching = true),
            ),
        ],
      ),
      body: Column(
        children: [
          if (widget.conversationId != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('This chat')),
                    ButtonSegment(value: false, label: Text('All chats')),
                  ],
                  selected: {_thisChatOnly},
                  onSelectionChanged: (value) => setState(() => _thisChatOnly = value.first),
                ),
              ),
            ),
          Expanded(
            child: items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                child: Text('Couldn’t load bookmarks', style: theme.textTheme.bodyLarge),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return _EmptyBookmarks(filtering: query.text.trim().isNotEmpty);
                }
                final canShowMore = list.length >= query.limit;
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: list.length + (canShowMore ? 1 : 0),
                  separatorBuilder: (_, __) => const Divider(indent: 16),
                  itemBuilder: (context, index) {
                    if (index == list.length) {
                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: Center(
                          child: TextButton(
                            onPressed: ref.read(bookmarksQueryProvider(scope).notifier).showMore,
                            child: const Text('Show more'),
                          ),
                        ),
                      );
                    }
                    final item = list[index];
                    return _BookmarkTile(
                      key: ValueKey(item.bookmarkId),
                      item: item,
                      showConversation: scope == null,
                      onOpen: () => _open(item),
                      onEditNote: () => _editNote(item),
                      onRemove: () => _remove(item),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BookmarkTile extends StatelessWidget {
  const _BookmarkTile({
    super.key,
    required this.item,
    required this.showConversation,
    required this.onOpen,
    required this.onEditNote,
    required this.onRemove,
  });

  final BookmarkItem item;
  final bool showConversation;
  final VoidCallback onOpen;
  final VoidCallback onEditNote;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    final String preview;
    if (item.kind == MessageKind.deleted) {
      preview = 'This message was deleted';
    } else if (item.preview.isNotEmpty) {
      preview = item.preview;
    } else if (item.mediaKind != null) {
      preview = _mediaLabel(item.mediaKind!);
    } else {
      preview = 'Empty message';
    }

    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          showConversation ? item.conversationTitle : (item.sender ?? 'System'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${formatShortDate(item.sentAt)}, ${formatClock(item.sentAt)}', style: muted),
                    ],
                  ),
                  if (showConversation && item.sender != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(item.sender!, style: theme.textTheme.labelLarge),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    preview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (item.note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sticky_note_2_outlined, size: 16, color: scheme.onTertiaryContainer),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                item.note!,
                                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onTertiaryContainer),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (value) => value == 'note' ? onEditNote() : onRemove(),
              itemBuilder: (context) => [
                PopupMenuItem(value: 'note', child: Text(item.note == null ? 'Add note' : 'Edit note')),
                const PopupMenuItem(value: 'remove', child: Text('Remove bookmark')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _mediaLabel(MediaKind kind) {
    switch (kind) {
      case MediaKind.image:
        return 'Photo';
      case MediaKind.audio:
        return 'Audio';
      case MediaKind.video:
        return 'Video';
      case MediaKind.document:
        return 'Document';
      case MediaKind.contact:
        return 'Contact';
      case MediaKind.other:
        return 'Attachment';
    }
  }
}

class _EmptyBookmarks extends StatelessWidget {
  const _EmptyBookmarks({required this.filtering});

  final bool filtering;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bookmark_border, size: 44, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(filtering ? 'No matching bookmarks' : 'No bookmarks yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              filtering
                  ? 'Try a different search.'
                  : 'Press and hold a message in any chat to bookmark it.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
