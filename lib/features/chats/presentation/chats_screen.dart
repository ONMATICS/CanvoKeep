import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../import/application/import_controller.dart';
import '../../import/application/import_capabilities.dart';
import '../../import/application/import_state.dart';
import '../../import/presentation/import_status_card.dart';
import '../application/chats_providers.dart';
import '../domain/chat_list_item.dart';
import 'widgets/chat_dialogs.dart';
import 'widgets/chat_list_states.dart';
import 'widgets/chat_list_tile.dart';

class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key});

  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching) {
      _searchController.clear();
      ref.read(chatSearchQueryProvider.notifier).update('');
    }
  }

  void _startImport() =>
      ref.read(importControllerProvider.notifier).pickAndImport();

  Future<void> _showMenu(ChatListItem item) async {
    final action = await showChatMenu(context, item.title);
    if (action == null || !mounted) return;

    switch (action) {
      case ChatMenuAction.rename:
        final name = await showRenameDialog(context, item.title);
        if (name != null) {
          await ref.read(chatActionsProvider).rename(item.id, name);
        }
      case ChatMenuAction.delete:
        final confirmed = await confirmDeleteChat(context, item.title);
        if (confirmed) {
          await ref.read(chatActionsProvider).delete(item.id);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final importState = ref.watch(importControllerProvider);
    final chats = ref.watch(chatListProvider);
    final query = ref.watch(chatSearchQueryProvider).trim();
    final importer = ref.read(importControllerProvider.notifier);
    final running = importState.isRunning;

    return Scaffold(
      appBar: AppBar(
        leading: _searching
            ? IconButton(
                tooltip: 'Close search',
                icon: const Icon(Icons.arrow_back),
                onPressed: _toggleSearch,
              )
            : null,
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: Theme.of(context).textTheme.titleMedium,
                decoration: const InputDecoration(
                  hintText: 'Search chats',
                  border: InputBorder.none,
                ),
                onChanged: ref.read(chatSearchQueryProvider.notifier).update,
              )
            : const Text('Chats'),
        actions: [
          if (!_searching) ...[
            IconButton(
              tooltip: 'Search chats',
              icon: const Icon(Icons.search),
              onPressed: _toggleSearch,
            ),
            IconButton(
              tooltip: 'Search messages',
              icon: const Icon(Icons.manage_search),
              onPressed: () => context.push('/search'),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (value) => context.push(
                value == 'bookmarks' ? '/bookmarks' : '/settings',
              ),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'bookmarks', child: Text('Bookmarks')),
                PopupMenuItem(value: 'settings', child: Text('Settings')),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: importSupported
          ? FloatingActionButton(
              tooltip: 'Import chat',
              onPressed: running ? null : _startImport,
              child: const Icon(Icons.add),
            )
          : null,
      body: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: double.infinity,
              child: importState.phase == ImportRunPhase.idle
                  ? const SizedBox.shrink()
                  : ImportStatusCard(
                      state: importState,
                      onCancel: importer.cancel,
                      onDismiss: importer.dismiss,
                      onOpen: (id) => context.push('/chat/$id'),
                    ),
            ),
          ),
          Expanded(
            child: chats.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => ChatListErrorView(
                onRetry: () => ref.invalidate(chatListProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return query.isEmpty
                      ? EmptyChatsView(
                          onImport: running ? null : _startImport,
                          importSupported: importSupported,
                        )
                      : NoSearchResultsView(query: query);
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(indent: 76),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return ChatListTile(
                      key: ValueKey(item.id),
                      item: item,
                      onTap: () => context.push('/chat/${item.id}'),
                      onLongPress: () => _showMenu(item),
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
