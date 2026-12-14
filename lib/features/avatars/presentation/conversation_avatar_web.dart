import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
      case PhotoAvatarRef():
        return initials;
      case BuiltInAvatarRef(:final avatar):
        return CircleAvatar(
          radius: radius,
          backgroundColor: avatar.color,
          child: Icon(avatar.icon, color: Colors.white, size: radius),
        );
    }
  }
}
