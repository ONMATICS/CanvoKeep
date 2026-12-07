import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/message_search_controller.dart';
import '../domain/search_models.dart';
import 'search_filter_bar.dart';
import 'search_result_tile.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.conversationId, this.returnResult = false});

  final int? conversationId;
  final bool returnResult;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 600) {
      ref.read(messageSearchProvider(widget.conversationId).notifier).loadMore();
    }
  }

  void _open(SearchHit hit) {
    if (widget.returnResult && widget.conversationId == hit.conversationId) {
      context.pop(hit.messageId);
    } else {
      context.push('/chat/${hit.conversationId}?m=${hit.messageId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = messageSearchProvider(widget.conversationId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _text,
          autofocus: true,
          textInputAction: TextInputAction.search,
          style: theme.textTheme.titleMedium,
          decoration: InputDecoration(
            hintText: widget.conversationId == null ? 'Search messages' : 'Search in this chat',
            border: InputBorder.none,
            suffixIcon: _text.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _text.clear();
                      controller.setText('');
                      setState(() {});
                    },
                  ),
          ),
          onChanged: (value) {
            controller.setText(value);
            setState(() {});
          },
        ),
      ),
      body: Column(
        children: [
          SearchFilterBar(
            filters: state.filters,
            conversationLocked: widget.conversationId != null,
            onChanged: controller.setFilters,
          ),
          if (state.loading && state.hits.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _body(context, state, controller)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, SearchState state, MessageSearchController controller) {
    if (!state.hasQuery) return const _Hint();
    if (state.error != null) return _ErrorView(message: state.error!, onRetry: controller.retry);
    if (state.loading && state.hits.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.searched && state.hits.isEmpty) {
      return _NoResults(
        hasFilters: state.filters.sender != null ||
            state.filters.from != null ||
            state.filters.to != null ||
            state.filters.attachment != null ||
            (widget.conversationId == null && state.filters.conversationId != null),
        onClearFilters: () => controller.setFilters(SearchFilters(conversationId: widget.conversationId)),
      );
    }

    return ListView.separated(
      controller: _scroll,
      itemCount: state.hits.length + (state.hasMore ? 1 : 0),
      separatorBuilder: (_, __) => const Divider(indent: 16),
      itemBuilder: (context, index) {
        if (index == state.hits.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          );
        }
        final hit = state.hits[index];
        return SearchResultTile(
          key: ValueKey(hit.messageId),
          hit: hit,
          terms: state.terms,
          showConversation: widget.conversationId == null,
          onTap: () => _open(hit),
        );
      },
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.manage_search, size: 44, color: muted),
            const SizedBox(height: 12),
            Text('Search your messages', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Type a word or part of a word. Use quotes for an exact phrase, or add filters to narrow things down.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.hasFilters, required this.onClearFilters});

  final bool hasFilters;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 44, color: muted),
            const SizedBox(height: 12),
            Text('No messages found', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              hasFilters ? 'Try fewer words or remove a filter.' : 'Try different or fewer words.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onClearFilters, child: const Text('Clear filters')),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
