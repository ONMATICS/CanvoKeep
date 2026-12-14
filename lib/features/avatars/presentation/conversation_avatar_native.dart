import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../chats/presentation/widgets/chat_avatar.dart';
import '../application/avatar_providers.dart';
import '../domain/avatar_ref.dart';

class ConversationAvatar extends ConsumerWidget {
  const ConversationAvatar({
    super.key,
    required this.conversationId,
    required this.name,
    this.radius = 26,
  });

  final int conversationId;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raw = ref.watch(
      avatarRefsProvider.select((a) => a.valueOrNull?[conversationId]),
    );
    final initials = ChatAvatar(name: name, radius: radius);

    switch (parseAvatarRef(raw)) {
      case InitialsAvatarRef():
        return initials;
      case BuiltInAvatarRef(:final avatar):
        return CircleAvatar(
          radius: radius,
          backgroundColor: avatar.color,
          child: Icon(avatar.icon, color: Colors.white, size: radius * 1.0),
        );
      case PhotoAvatarRef():
        final file = resolveAvatarFile(ref.read(privateStorageProvider), raw);
        if (file == null) return initials;
        final pixels = (radius * 2 * MediaQuery.devicePixelRatioOf(context))
            .round();
        return ClipOval(
          child: Image.file(
            file,
            key: ValueKey(raw),
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            cacheWidth: pixels,
            gaplessPlayback: true,
            errorBuilder: (context, error, stack) => initials,
          ),
        );
    }
  }
}
