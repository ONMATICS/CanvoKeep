import 'package:material_ui/material_ui.dart';

import '../../../../data/db/enums.dart';
import '../../domain/chat_list_item.dart';

class ChatPreviewLine extends StatelessWidget {
  const ChatPreviewLine({super.key, required this.preview});

  final ChatPreview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodyMedium?.copyWith(color: color);

    IconData? icon;
    var text = preview.text;
    var italic = false;

    switch (preview.kind) {
      case MessageKind.system:
        italic = true;
      case MessageKind.deleted:
        icon = Icons.block;
        text = 'This message was deleted';
        italic = true;
      case MessageKind.media:
        icon = _iconFor(preview.mediaKind);
        if (text.isEmpty) text = _labelFor(preview.mediaKind);
      case MessageKind.text:
        break;
    }

    final sender = preview.sender;
    if (sender != null && preview.kind != MessageKind.system && text.isNotEmpty) {
      text = '$sender: $text';
    }

    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: italic ? style?.copyWith(fontStyle: FontStyle.italic) : style,
          ),
        ),
      ],
    );
  }

  static IconData _iconFor(MediaKind? kind) {
    switch (kind) {
      case MediaKind.image:
        return Icons.photo_camera_outlined;
      case MediaKind.audio:
        return Icons.mic_none_rounded;
      case MediaKind.video:
        return Icons.videocam_outlined;
      case MediaKind.document:
        return Icons.description_outlined;
      case MediaKind.contact:
        return Icons.person_outline;
      case MediaKind.other:
      case null:
        return Icons.attach_file;
    }
  }

  static String _labelFor(MediaKind? kind) {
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
      case null:
        return 'Attachment';
    }
  }
}
