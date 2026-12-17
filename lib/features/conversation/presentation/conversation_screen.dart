import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../../data/repositories/message_navigation_repository.dart';
import '../../appearance/application/appearance_providers.dart';
import '../../appearance/domain/chat_palette.dart';
import '../../appearance/domain/conversation_appearance.dart';
import '../../avatars/presentation/conversation_avatar.dart';
import '../../media/application/media_providers.dart';
import '../../search/domain/search_formatters.dart';
import '../application/conversation_controller.dart';
import '../application/conversation_providers.dart';
import '../application/reading_position_saver.dart';
import 'conversation_states.dart';
import 'message_list.dart';

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    this.focusMessageId,
  });

  final int conversationId;
  final int? focusMessageId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen>
    with WidgetsBindingObserver {
  late final ReadingPositionSaver _saver;
  late bool _focusPending = widget.focusMessageId != null;
  int? _highlightId;
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    _saver = ReadingPositionSaver(
      conversationId: widget.conversationId,
      write: ref.read(readingPositionRepositoryProvider).save,
    );
    WidgetsBinding.instance.addObserver(this);

    final focus = widget.focusMessageId;
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFocused(focus));
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _saver.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _saver.flush();
    if (state == AppLifecycleState.paused) {
      ref.read(audioPlaybackProvider.notifier).pause();
    }
  }

  ConversationController get _controller =>
      ref.read(conversationControllerProvider(widget.conversationId).notifier);

  Future<void> _openFocused(int messageId) async {
    final provider = conversationControllerProvider(widget.conversationId);
    try {
      await ref.read(provider.future);
    } catch (_) {}
    if (!mounted) return;
    await _jumpTo(messageId);
    if (mounted) setState(() => _focusPending = false);
  }

  Future<void> _jumpTo(int messageId) async {
    final found = await _controller.jumpToMessage(messageId);
    if (!mounted) return;
    if (found) {
      _flash(messageId);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That message is no longer available.')),
      );
    }
  }

  void _flash(int messageId) {
    _highlightTimer?.cancel();
    setState(() => _highlightId = messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  Future<void> _openSearch() async {
    final result = await context.push<int>(
      '/search?c=${widget.conversationId}&r=1',
    );
    if (result != null && mounted) await _jumpTo(result);
  }

  Future<void> _openBookmarks() async {
    final result = await context.push<int>(
      '/bookmarks?c=${widget.conversationId}&r=1',
    );
    if (result != null && mounted) await _jumpTo(result);
  }

  Future<void> _openInfo() async {
    final result = await context.push<int>(
      '/chat/${widget.conversationId}/info',
    );
    if (result != null && mounted) await _jumpTo(result);
  }

  Future<void> _pickDate() async {
    final details = await ref.read(
      conversationDetailsProvider(widget.conversationId).future,
    );
    if (!mounted) return;

    final now = DateTime.now();
    final first = details?.firstMessageAt;
    final last = details?.lastMessageAt;
    final firstDate = first == null
        ? DateTime(2009)
        : DateTime(first.year, first.month, first.day);
    final lastDate = last == null
        ? DateTime(now.year, now.month, now.day)
        : DateTime(last.year, last.month, last.day);
    final safeLast = lastDate.isBefore(firstDate) ? firstDate : lastDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: safeLast,
      firstDate: firstDate,
      lastDate: safeLast,
      helpText: 'Jump to date',
    );
    if (picked == null || !mounted) return;

    final day = DateTime.utc(picked.year, picked.month, picked.day);
    final lookup = await _controller.jumpToDate(day);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    switch (lookup.kind) {
      case DateJumpKind.exact:
        _flash(lookup.messageId!);
      case DateJumpKind.earlier:
        _flash(lookup.messageId!);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'No messages on ${formatShortDate(day)}. Showing the closest earlier message from '
              '${formatShortDate(lookup.messageDate!)}.',
            ),
          ),
        );
      case DateJumpKind.beforeStart:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'This chat starts on ${formatShortDate(lookup.firstMessageDate!)}.',
            ),
            action: SnackBarAction(
              label: 'Go to first message',
              onPressed: () => _jumpTo(lookup.firstMessageId!),
            ),
          ),
        );
      case DateJumpKind.empty:
        messenger.showSnackBar(
          const SnackBar(content: Text('There are no messages in this chat.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.conversationId;
    final provider = conversationControllerProvider(id);
    final view = ref.watch(provider);
    final owner = ref.watch(conversationOwnerProvider(id)).valueOrNull;
    final details = ref.watch(conversationDetailsProvider(id)).valueOrNull;
    final theme = Theme.of(context);
    final controller = ref.read(provider.notifier);
    ref.listen(audioPlaybackProvider, (_, __) {});
    final title = details?.title ?? 'Chat';
    final appearance =
        ref.watch(conversationAppearanceProvider(id)).valueOrNull ??
        const ConversationAppearance();
    final colors = resolveChatColors(appearance, theme.colorScheme);
    final wallpaperAsset = wallpaperAssetForBackground(appearance.backgroundId);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _openInfo,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                ConversationAvatar(conversationId: id, name: title, radius: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (details != null)
                        Text(
                          '${formatCount(details.messageCount)} messages',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Search in chat',
            icon: const Icon(Icons.search),
            onPressed: _openSearch,
          ),
          IconButton(
            tooltip: 'Jump to date',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: _pickDate,
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              if (value == 'bookmarks') _openBookmarks();
              if (value == 'info') _openInfo();
              if (value == 'customize') context.push('/chat/$id/customize');
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'bookmarks', child: Text('Bookmarks')),
              PopupMenuItem(value: 'info', child: Text('Chat info')),
              PopupMenuItem(value: 'customize', child: Text('Customize chat')),
            ],
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (wallpaperAsset != null)
            Opacity(
              opacity: theme.brightness == Brightness.dark ? 0.16 : 1,
              child: Image.asset(
                wallpaperAsset,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
              ),
            ),
          _focusPending
              ? const Center(child: CircularProgressIndicator())
              : view.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, __) => ConversationErrorView(
                    onRetry: () => ref.invalidate(provider),
                  ),
                  data: (data) => data.rows.isEmpty
                      ? const EmptyConversationView()
                      : MessageListView(
                          key: ValueKey(data.generation),
                          view: data,
                          ownerSender: owner,
                          isGroupConversation: details?.isGroup ?? false,
                          highlightId: _highlightId,
                          onLoadOlder: controller.loadOlder,
                          onLoadNewer: controller.loadNewer,
                          onTopVisible: _saver.update,
                          onJumpToLatest: controller.jumpToLatest,
                        ),
                ),
        ],
      ),
    );
  }
}
