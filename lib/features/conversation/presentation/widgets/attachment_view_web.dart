import 'package:material_ui/material_ui.dart';

import '../../../../data/db/enums.dart';
import '../../../media/presentation/media_info_tile.dart';
import '../../domain/chat_message.dart';

const attachmentMissingLabel = 'Attachment not in export';
const attachmentOmittedLabel = 'Media omitted from export';
const attachmentUnavailableLabel = 'File unavailable';

class AttachmentView extends StatelessWidget {
  const AttachmentView({
    super.key,
    required this.conversationId,
    required this.attachment,
  });

  final int conversationId;
  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    switch (attachment.availability) {
      case Availability.omitted:
        return const MediaInfoTile(
          icon: Icons.hide_image_outlined,
          title: attachmentOmittedLabel,
        );
      case Availability.missing:
        return MediaInfoTile(
          icon: Icons.broken_image_outlined,
          title: attachmentMissingLabel,
          subtitle: attachment.originalFilename,
        );
      case Availability.available:
        return MediaInfoTile(
          icon: Icons.attach_file,
          title: 'Media playback isn’t available on Web',
          subtitle: attachment.originalFilename,
        );
    }
  }
}
