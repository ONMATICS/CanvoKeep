import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/avatar_providers.dart';
import '../domain/avatar_ref.dart';
import '../domain/built_in_avatars.dart';

Future<void> showAvatarPicker(
  BuildContext context,
  WidgetRef ref,
  int conversationId,
) async {
  final service = ref.read(avatarServiceProvider);
  final picker = ref.read(avatarImagePickerProvider);
  final current = (await ref.read(avatarRefsProvider.future))[conversationId];
  if (!context.mounted) return;
  final rootContext = Navigator.of(context, rootNavigator: true).context;
  final messenger = ScaffoldMessenger.of(context);
  if (!rootContext.mounted) return;

  final choice = await showModalBottomSheet<_AvatarChoice>(
    context: rootContext,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _AvatarSheet(hasAvatar: parseAvatarRef(current) is! InitialsAvatarRef),
  );
  if (!context.mounted) return;
  if (choice == null) return;

  try {
    switch (choice) {
      case _PickFromGallery():
        await service.pickAndSet(conversationId, picker);
      case _UseBuiltIn(:final id):
        await service.setBuiltIn(conversationId, id);
      case _RemoveAvatar():
        await service.remove(conversationId);
    }
  } catch (_) {
    if (!messenger.mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('That image couldn’t be used.')),
    );
  }
}

sealed class _AvatarChoice {
  const _AvatarChoice();
}

class _PickFromGallery extends _AvatarChoice {
  const _PickFromGallery();
}

class _UseBuiltIn extends _AvatarChoice {
  const _UseBuiltIn(this.id);

  final String id;
}

class _RemoveAvatar extends _AvatarChoice {
  const _RemoveAvatar();
}

class _AvatarSheet extends StatelessWidget {
  const _AvatarSheet({required this.hasAvatar});

  final bool hasAvatar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, const _PickFromGallery()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                'Built-in avatars',
                style: theme.textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final avatar in builtInAvatars)
                    Semantics(
                      label: avatar.label,
                      button: true,
                      child: InkResponse(
                        onTap: () =>
                            Navigator.pop(context, _UseBuiltIn(avatar.id)),
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: avatar.color,
                          child: Icon(avatar.icon, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (hasAvatar)
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  'Remove avatar',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                onTap: () => Navigator.pop(context, const _RemoveAvatar()),
              ),
          ],
        ),
      ),
    );
  }
}
