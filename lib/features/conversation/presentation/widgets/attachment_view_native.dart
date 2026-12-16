import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../data/db/enums.dart';
import '../../application/conversation_providers.dart';
import '../../application/thumbnail_service.dart';
import '../../domain/chat_message.dart';
import '../image_viewer_screen.dart';

import '../../../media/application/media_providers.dart';
import '../../../media/application/media_resolver.dart';
import '../../../media/domain/media_formats.dart';
import '../../../media/presentation/audio_message_view.dart';
import '../../../media/presentation/contact_sheet.dart';
import '../../../media/presentation/file_attachment_tile.dart';
import '../../../media/presentation/media_info_tile.dart';
import '../../../media/presentation/video_message_view.dart';

const attachmentMissingLabel = 'Attachment not in export';
const attachmentOmittedLabel = 'Media omitted from export';
const attachmentUnavailableLabel = 'File unavailable';
const attachmentUnreadableLabel = 'Image can’t be shown';

const _viewableImages = {'jpg', 'jpeg', 'png', 'webp', 'gif'};

class AttachmentView extends ConsumerWidget {
  const AttachmentView({
    super.key,
    required this.conversationId,
    required this.attachment,
  });

  final int conversationId;
  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref
        .read(mediaResolverProvider)
        .resolve(attachment, checkExists: false);
    if (!base.isOk) {
      switch (base.problem!) {
        case MediaProblem.omitted:
          return const MediaInfoTile(
            icon: Icons.hide_image_outlined,
            title: attachmentOmittedLabel,
          );
        case MediaProblem.notInExport:
          return MediaInfoTile(
            icon: Icons.broken_image_outlined,
            title: attachmentMissingLabel,
            subtitle: attachment.originalFilename,
          );
        case MediaProblem.invalidPath:
        case MediaProblem.unsupported:
        case MediaProblem.fileMissing:
          return MediaInfoTile(
            icon: Icons.error_outline,
            title: attachmentUnavailableLabel,
            subtitle: attachment.originalFilename,
          );
      }
    }

    final extension = mediaExtensionOf(attachment.originalFilename);
    switch (attachment.kind) {
      case MediaKind.image:
        if (_viewableImages.contains(extension)) {
          return ImageAttachmentView(
            conversationId: conversationId,
            attachment: attachment,
          );
        }
        return FileAttachmentTile(attachment: attachment);
      case MediaKind.audio:
        if (audioPlaybackExtensions.contains(extension)) {
          return AudioMessageView(
            conversationId: conversationId,
            attachment: attachment,
          );
        }
        return FileAttachmentTile(
          attachment: attachment,
          note: _unsupportedNote(extension),
        );
      case MediaKind.video:
        if (videoPlaybackExtensions.contains(extension)) {
          return VideoMessageView(
            conversationId: conversationId,
            attachment: attachment,
          );
        }
        return FileAttachmentTile(
          attachment: attachment,
          note: _unsupportedNote(extension),
        );
      case MediaKind.contact:
        return FileAttachmentTile(
          attachment: attachment,
          onTap: () => _showContact(context, ref),
        );
      case MediaKind.document:
      case MediaKind.other:
        return FileAttachmentTile(attachment: attachment);
    }
  }

  void _showContact(BuildContext context, WidgetRef ref) {
    final resolution = ref.read(mediaResolverProvider).resolve(attachment);
    if (!resolution.isOk) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mediaProblemMessage(resolution.problem!))),
      );
      return;
    }
    showContactSheet(context, file: resolution.file!, attachment: attachment);
  }

  static String _unsupportedNote(String extension) => extension.isEmpty
      ? 'Playback isn’t supported. Tap to open in another app.'
      : '.$extension playback isn’t supported. Tap to open in another app.';
}

class ImageAttachmentView extends ConsumerStatefulWidget {
  const ImageAttachmentView({
    super.key,
    required this.conversationId,
    required this.attachment,
  });

  final int conversationId;
  final ChatAttachment attachment;

  @override
  ConsumerState<ImageAttachmentView> createState() =>
      _ImageAttachmentViewState();
}

class _ImageAttachmentViewState extends ConsumerState<ImageAttachmentView> {
  late final Future<ThumbnailResult> _thumbnail = ref
      .read(thumbnailServiceProvider)
      .ensure(widget.conversationId, widget.attachment);

  void _open() {
    final File file;
    try {
      file = ref
          .read(privateStorageProvider)
          .resolve(widget.attachment.localPath!);
    } on ArgumentError {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImageViewerScreen(
          file: file,
          title: widget.attachment.originalFilename,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return FutureBuilder<ThumbnailResult>(
      future: _thumbnail,
      builder: (context, snapshot) {
        final result = snapshot.data;
        if (result == null) {
          return Container(
            width: mediaTileWidth,
            height: mediaPreviewHeight,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
          );
        }
        switch (result.status) {
          case ThumbnailStatus.ready:
            return GestureDetector(
              onTap: _open,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  result.file!,
                  width: mediaTileWidth,
                  height: mediaPreviewHeight,
                  fit: BoxFit.contain,
                  cacheWidth: 480,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stack) => const MediaInfoTile(
                    icon: Icons.broken_image_outlined,
                    title: attachmentUnreadableLabel,
                  ),
                ),
              ),
            );
          case ThumbnailStatus.missing:
            return MediaInfoTile(
              icon: Icons.broken_image_outlined,
              title: attachmentMissingLabel,
              subtitle: widget.attachment.originalFilename,
            );
          case ThumbnailStatus.invalid:
            return MediaInfoTile(
              icon: Icons.error_outline,
              title: attachmentUnavailableLabel,
              subtitle: widget.attachment.originalFilename,
            );
          case ThumbnailStatus.failed:
            return MediaInfoTile(
              icon: Icons.broken_image_outlined,
              title: attachmentUnreadableLabel,
              subtitle: widget.attachment.originalFilename,
            );
        }
      },
    );
  }
}
