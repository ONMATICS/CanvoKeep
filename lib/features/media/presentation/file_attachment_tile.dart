import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../../data/db/enums.dart';
import '../../conversation/domain/chat_message.dart';
import '../application/external_file_opener.dart';
import '../application/media_providers.dart';
import '../application/media_resolver.dart';
import 'media_info_tile.dart';

Future<void> openAttachmentExternally(
  BuildContext context,
  WidgetRef ref,
  ChatAttachment attachment,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final resolution = ref.read(mediaResolverProvider).resolve(attachment);
  if (!resolution.isOk) {
    messenger.showSnackBar(SnackBar(content: Text(mediaProblemMessage(resolution.problem!))));
    return;
  }
  final outcome = await ref.read(externalFileOpenerProvider).open(resolution.file!);
  if (outcome != OpenOutcome.opened) {
    messenger.showSnackBar(SnackBar(content: Text(openOutcomeMessage(outcome))));
  }
}

class FileAttachmentTile extends ConsumerWidget {
  const FileAttachmentTile({super.key, required this.attachment, this.note, this.onTap});

  final ChatAttachment attachment;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = formatFileSize(attachment.sizeBytes);
    final secondary = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap ?? () => openAttachmentExternally(context, ref, attachment),
        child: Container(
          width: mediaTileWidth,
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(_icon(attachment.kind), color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attachment.originalFilename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text([_label(attachment.kind), if (size.isNotEmpty) size].join(' · '), style: secondary),
                    if (note != null) Text(note!, style: secondary),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                attachment.kind == MediaKind.contact ? Icons.chevron_right : Icons.open_in_new,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _icon(MediaKind kind) {
    switch (kind) {
      case MediaKind.image:
        return Icons.image_outlined;
      case MediaKind.audio:
        return Icons.mic_none_rounded;
      case MediaKind.video:
        return Icons.videocam_outlined;
      case MediaKind.document:
        return Icons.description_outlined;
      case MediaKind.contact:
        return Icons.person_outline;
      case MediaKind.other:
        return Icons.attach_file;
    }
  }

  static String _label(MediaKind kind) {
    switch (kind) {
      case MediaKind.image:
        return 'Image';
      case MediaKind.audio:
        return 'Audio';
      case MediaKind.video:
        return 'Video';
      case MediaKind.document:
        return 'Document';
      case MediaKind.contact:
        return 'Contact';
      case MediaKind.other:
        return 'File';
    }
  }
}
