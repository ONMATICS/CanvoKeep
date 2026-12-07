import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../conversation/application/conversation_providers.dart';
import '../application/search_providers.dart';
import '../domain/search_formatters.dart';
import '../domain/search_models.dart';

const _attachmentLabels = {
  AttachmentFilter.any: 'Any attachment',
  AttachmentFilter.image: 'Photos',
  AttachmentFilter.video: 'Videos',
  AttachmentFilter.audio: 'Audio',
  AttachmentFilter.document: 'Documents',
};

class SearchFilterBar extends ConsumerWidget {
  const SearchFilterBar({
    super.key,
    required this.filters,
    required this.conversationLocked,
    required this.onChanged,
  });

  final SearchFilters filters;
  final bool conversationLocked;
  final ValueChanged<SearchFilters> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(searchConversationsProvider).valueOrNull;
    final conversationId = filters.conversationId;
    String? conversationTitle;
    if (conversationId != null && conversations != null) {
      for (final c in conversations) {
        if (c.id == conversationId) conversationTitle = c.title;
      }
    }

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          if (!conversationLocked)
            _chip(
              label: conversationId == null ? 'All chats' : (conversationTitle ?? 'Chat'),
              icon: Icons.forum_outlined,
              active: conversationId != null,
              onPressed: () => _pickConversation(context, ref),
              onClear: conversationId == null ? null : () => onChanged(filters.withConversation(null)),
            ),
          if (conversationId != null)
            _chip(
              label: filters.sender ?? 'Sender',
              icon: Icons.person_outline,
              active: filters.sender != null,
              onPressed: () => _pickSender(context, ref, conversationId),
              onClear: filters.sender == null ? null : () => onChanged(filters.withSender(null)),
            ),
          _chip(
            label: formatDateRangeLabel(filters.from, filters.to),
            icon: Icons.date_range_outlined,
            active: filters.from != null || filters.to != null,
            onPressed: () => _pickDates(context),
            onClear: (filters.from == null && filters.to == null)
                ? null
                : () => onChanged(filters.withDates(null, null)),
          ),
          _chip(
            label: filters.attachment == null ? 'Attachments' : _attachmentLabels[filters.attachment]!,
            icon: Icons.attach_file,
            active: filters.attachment != null,
            onPressed: () => _pickAttachment(context),
            onClear: filters.attachment == null ? null : () => onChanged(filters.withAttachment(null)),
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onPressed,
    VoidCallback? onClear,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: InputChip(
        avatar: Icon(icon, size: 18),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        selected: active,
        showCheckmark: false,
        onPressed: onPressed,
        onDeleted: onClear,
      ),
    );
  }

  Future<void> _pickConversation(BuildContext context, WidgetRef ref) async {
    final conversations = await ref.read(searchConversationsProvider.future);
    if (!context.mounted) return;
    final selected = await showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: const Text('All chats'),
            selected: filters.conversationId == null,
            onTap: () => Navigator.pop(context, -1),
          ),
          for (final c in conversations)
            ListTile(
              title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              selected: filters.conversationId == c.id,
              onTap: () => Navigator.pop(context, c.id),
            ),
        ],
      ),
    );
    if (selected == null) return;
    onChanged(filters.withConversation(selected == -1 ? null : selected));
  }

  Future<void> _pickSender(BuildContext context, WidgetRef ref, int conversationId) async {
    final senders = await ref.read(conversationSendersProvider(conversationId).future);
    if (!context.mounted) return;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: const Text('Anyone'),
            selected: filters.sender == null,
            onTap: () => Navigator.pop(context, ''),
          ),
          for (final s in senders)
            ListTile(
              title: Text(s.sender, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${s.count} messages'),
              selected: filters.sender == s.sender,
              onTap: () => Navigator.pop(context, s.sender),
            ),
        ],
      ),
    );
    if (selected == null) return;
    onChanged(filters.withSender(selected.isEmpty ? null : selected));
  }

  Future<void> _pickDates(BuildContext context) async {
    final now = DateTime.now();
    final from = filters.from;
    final to = filters.to;
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2009),
      lastDate: DateTime(now.year, now.month, now.day).add(const Duration(days: 1)),
      initialDateRange: (from != null && to != null)
          ? DateTimeRange(start: DateTime(from.year, from.month, from.day), end: DateTime(to.year, to.month, to.day))
          : null,
    );
    if (range == null) return;
    onChanged(filters.withDates(
      DateTime.utc(range.start.year, range.start.month, range.start.day),
      DateTime.utc(range.end.year, range.end.month, range.end.day),
    ));
  }

  Future<void> _pickAttachment(BuildContext context) async {
    final selected = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('No attachment filter'),
              selected: filters.attachment == null,
              onTap: () => Navigator.pop(context, false),
            ),
            for (final entry in _attachmentLabels.entries)
              ListTile(
                title: Text(entry.value),
                selected: filters.attachment == entry.key,
                onTap: () => Navigator.pop(context, entry.key),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    onChanged(filters.withAttachment(selected is AttachmentFilter ? selected : null));
  }
}
