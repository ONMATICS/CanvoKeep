import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../conversation/domain/chat_message.dart';
import '../application/bookmark_providers.dart';
import 'bookmark_note_dialog.dart';

enum _MessageAction { copy, bookmark, bookmarkWithNote, editNote, removeBookmark }

Future<void> showMessageActions(BuildContext context, WidgetRef ref, ChatMessage message) async {
  final repository = ref.read(bookmarkRepositoryProvider);
  final rootContext = Navigator.of(context, rootNavigator: true).context;
  final messenger = ScaffoldMessenger.of(context);

  final bookmark = await repository.find(message.id);
  if (!rootContext.mounted) return;

  final action = await showModalBottomSheet<_MessageAction>(
    context: rootContext,
    showDragHandle: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy text'),
                onTap: () => Navigator.pop(context, _MessageAction.copy),
              ),
            if (bookmark == null) ...[
              ListTile(
                leading: const Icon(Icons.bookmark_add_outlined),
                title: const Text('Bookmark'),
                onTap: () => Navigator.pop(context, _MessageAction.bookmark),
              ),
              ListTile(
                leading: const Icon(Icons.edit_note),
                title: const Text('Bookmark with note…'),
                onTap: () => Navigator.pop(context, _MessageAction.bookmarkWithNote),
              ),
            ] else ...[
              ListTile(
                leading: const Icon(Icons.edit_note),
                title: Text(bookmark.note == null ? 'Add note…' : 'Edit note…'),
                onTap: () => Navigator.pop(context, _MessageAction.editNote),
              ),
              ListTile(
                leading: Icon(Icons.bookmark_remove_outlined, color: scheme.error),
                title: Text('Remove bookmark', style: TextStyle(color: scheme.error)),
                onTap: () => Navigator.pop(context, _MessageAction.removeBookmark),
              ),
            ],
          ],
        ),
      );
    },
  );
  if (action == null || !rootContext.mounted) return;

  switch (action) {
    case _MessageAction.copy:
      await Clipboard.setData(ClipboardData(text: message.body));
      messenger.showSnackBar(
        const SnackBar(content: Text('Message copied'), duration: Duration(seconds: 1)),
      );
    case _MessageAction.bookmark:
      await repository.add(message.id);
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Bookmarked'),
          action: SnackBarAction(
            label: 'Add note',
            onPressed: () async {
              final note = await showBookmarkNoteDialog(rootContext);
              if (note != null) await repository.setNote(message.id, note);
            },
          ),
        ),
      );
    case _MessageAction.bookmarkWithNote:
      final created = await showBookmarkNoteDialog(rootContext);
      if (created != null) await repository.add(message.id, note: created);
    case _MessageAction.editNote:
      final edited = await showBookmarkNoteDialog(rootContext, initial: bookmark?.note);
      if (edited != null) await repository.setNote(message.id, edited);
    case _MessageAction.removeBookmark:
      await repository.remove(message.id);
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Bookmark removed'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => repository.add(message.id, note: bookmark?.note),
          ),
        ),
      );
  }
}
