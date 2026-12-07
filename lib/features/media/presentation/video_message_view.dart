import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../conversation/application/thumbnail_service.dart';
import '../../conversation/domain/chat_message.dart';
import '../application/media_providers.dart';
import '../application/media_resolver.dart';
import '../domain/media_formats.dart';
import 'audio_message_view.dart';
import 'media_info_tile.dart';
import 'video_player_screen.dart';

class VideoMessageView extends ConsumerStatefulWidget {
  const VideoMessageView({super.key, required this.conversationId, required this.attachment});

  final int conversationId;
  final ChatAttachment attachment;

  @override
  ConsumerState<VideoMessageView> createState() => _VideoMessageViewState();
}

class _VideoMessageViewState extends ConsumerState<VideoMessageView> {
  late final MediaResolution _resolution = ref.read(mediaResolverProvider).resolve(
        widget.attachment,
        supportedExtensions: videoPlaybackExtensions,
      );
  late final Future<ThumbnailResult>? _thumbnail = _resolution.isOk
      ? ref.read(videoThumbnailServiceProvider).ensure(widget.conversationId, widget.attachment)
      : null;

  void _play(File file) {
    ref.read(audioPlaybackProvider.notifier).stop();
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => VideoPlayerScreen(file: file, title: widget.attachment.originalFilename),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final resolution = _resolution;
    if (!resolution.isOk) {
      return MediaInfoTile(
        icon: Icons.videocam_off_outlined,
        title: resolution.problem == MediaProblem.fileMissing
            ? mediaFileMissingLabel
            : mediaProblemMessage(resolution.problem!),
        subtitle: widget.attachment.originalFilename,
      );
    }

    return FutureBuilder<ThumbnailResult>(
      future: _thumbnail,
      builder: (context, snapshot) {
        final file = snapshot.data?.status == ThumbnailStatus.ready ? snapshot.data!.file : null;
        return _VideoTile(
          thumbnail: file,
          sizeLabel: formatFileSize(widget.attachment.sizeBytes),
          onTap: () => _play(resolution.file!),
        );
      },
    );
  }
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.thumbnail, required this.sizeLabel, required this.onTap});

  final File? thumbnail;
  final String sizeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: mediaTileWidth,
          height: mediaPreviewHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumbnail != null)
                Image.file(
                  thumbnail!,
                  fit: BoxFit.cover,
                  cacheWidth: 480,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => ColoredBox(color: scheme.surfaceContainerHighest),
                )
              else
                ColoredBox(color: scheme.surfaceContainerHighest),
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
                ),
              ),
              if (sizeLabel.isNotEmpty)
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam, size: 14, color: Colors.white),
                        const SizedBox(width: 4),
                        Text(sizeLabel, style: const TextStyle(color: Colors.white, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
