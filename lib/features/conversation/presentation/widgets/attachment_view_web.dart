import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/db/enums.dart';
import '../../../../app/providers.dart';
import '../../../media/application/web_media_urls.dart';
import '../../../media/domain/media_formats.dart';
import '../../../media/presentation/media_info_tile.dart';
import '../../domain/chat_message.dart';

const attachmentMissingLabel = 'Attachment not in export';
const attachmentOmittedLabel = 'Media omitted from export';
const attachmentUnavailableLabel = 'File unavailable';

class AttachmentView extends ConsumerStatefulWidget {
  const AttachmentView({
    super.key,
    required this.conversationId,
    required this.attachment,
  });

  final int conversationId;
  final ChatAttachment attachment;

  @override
  ConsumerState<AttachmentView> createState() => _AttachmentViewState();
}

class _AttachmentViewState extends ConsumerState<AttachmentView> {
  Future<_WebMediaLoad>? _load;
  String? _objectUrl;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    if (widget.attachment.availability == Availability.available &&
        widget.attachment.localPath != null &&
        widget.attachment.localPath!.isNotEmpty) {
      _load = _loadMedia();
    }
  }

  Future<_WebMediaLoad> _loadMedia() async {
    try {
      final storage = ref.read(privateStorageProvider);
      final bytes = await storage.read(widget.attachment.localPath!);
      if (_disposed) return const _WebMediaLoad.missing();
      if (bytes == null) return const _WebMediaLoad.missing();
      final url = createMediaObjectUrl(
        bytes,
        widget.attachment.originalFilename,
      );
      if (_disposed) {
        revokeMediaObjectUrl(url);
        return const _WebMediaLoad.missing();
      }
      _objectUrl = url;
      return _WebMediaLoad.ready(url);
    } catch (_) {
      return const _WebMediaLoad.missing();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    revokeMediaObjectUrl(_objectUrl);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attachment = widget.attachment;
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
        if (attachment.localPath == null || attachment.localPath!.isEmpty) {
          return MediaInfoTile(
            icon: Icons.error_outline,
            title: attachmentUnavailableLabel,
            subtitle: attachment.originalFilename,
          );
        }
        return FutureBuilder<_WebMediaLoad>(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const _WebLoadingTile();
            }
            final result = snapshot.data;
            if (result == null || result.missing) {
              return MediaInfoTile(
                icon: Icons.broken_image_outlined,
                title: 'This file is missing from browser storage.',
                subtitle: attachment.originalFilename,
              );
            }
            final url = result.url!;
            final extension = mediaExtensionOf(attachment.originalFilename);
            switch (attachment.kind) {
              case MediaKind.image:
                if ({'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(extension)) {
                  return _WebImageAttachment(url: url, attachment: attachment);
                }
                return _WebDocumentTile(attachment: attachment, objectUrl: url);
              case MediaKind.video:
                if (videoPlaybackExtensions.contains(extension)) {
                  return _WebVideoAttachment(url: url, attachment: attachment);
                }
                return _WebDocumentTile(
                  attachment: attachment,
                  objectUrl: url,
                  note: '.$extension playback isn’t supported.',
                );
              case MediaKind.audio:
                if (audioPlaybackExtensions.contains(extension)) {
                  return _WebAudioAttachment(url: url, attachment: attachment);
                }
                return _WebDocumentTile(
                  attachment: attachment,
                  objectUrl: url,
                  note: '.$extension playback isn’t supported.',
                );
              case MediaKind.document:
              case MediaKind.other:
              case MediaKind.contact:
                return _WebDocumentTile(attachment: attachment, objectUrl: url);
            }
          },
        );
    }
  }
}

class _WebMediaLoad {
  const _WebMediaLoad.ready(this.url) : missing = false;
  const _WebMediaLoad.missing() : url = null, missing = true;

  final String? url;
  final bool missing;
}

class _WebLoadingTile extends StatelessWidget {
  const _WebLoadingTile();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: mediaTileWidth,
      height: mediaPreviewHeight,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}

class _WebImageAttachment extends StatelessWidget {
  const _WebImageAttachment({required this.url, required this.attachment});

  final String url;
  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) =>
              _WebImageViewer(url: url, title: attachment.originalFilename),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url,
          width: mediaTileWidth,
          height: mediaPreviewHeight,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const MediaInfoTile(
            icon: Icons.broken_image_outlined,
            title: 'Image can’t be shown',
          ),
        ),
      ),
    );
  }
}

class _WebImageViewer extends StatefulWidget {
  const _WebImageViewer({required this.url, required this.title});

  final String url;
  final String title;

  @override
  State<_WebImageViewer> createState() => _WebImageViewerState();
}

class _WebImageViewerState extends State<_WebImageViewer> {
  bool _showChrome = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showChrome
          ? AppBar(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              title: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : null,
      body: GestureDetector(
        onTap: () => setState(() => _showChrome = !_showChrome),
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(child: Image.network(widget.url, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}

class _WebVideoAttachment extends StatelessWidget {
  const _WebVideoAttachment({required this.url, required this.attachment});

  final String url;
  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = attachment.sizeBytes == null
        ? ''
        : _formatBytes(attachment.sizeBytes!);
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) =>
              _WebVideoViewer(url: url, title: attachment.originalFilename),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: mediaTileWidth,
          height: mediaPreviewHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: scheme.surfaceContainerHighest),
              const Center(
                child: CircleAvatar(
                  radius: 26,
                  backgroundColor: Colors.black54,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
              if (size.isNotEmpty)
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      size,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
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

class _WebVideoViewer extends StatelessWidget {
  const _WebVideoViewer({required this.url, required this.title});

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: HtmlElementView.fromTagName(
          tagName: 'video',
          onElementCreated: (element) {
            final video = element as dynamic;
            video.src = url;
            video.controls = true;
            video.autoplay = true;
            video.playsInline = true;
            video.style.width = '100%';
            video.style.height = '100%';
            video.style.objectFit = 'contain';
          },
        ),
      ),
    );
  }
}

class _WebAudioAttachment extends StatelessWidget {
  const _WebAudioAttachment({required this.url, required this.attachment});

  final String url;
  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final voice = isVoiceNote(attachment.originalFilename);
    return Container(
      width: mediaTileWidth,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (voice)
            Text('Voice message', style: Theme.of(context).textTheme.bodyMedium)
          else
            Text(
              attachment.originalFilename,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          const SizedBox(height: 6),
          SizedBox(
            width: mediaTileWidth - 16,
            height: 44,
            child: HtmlElementView.fromTagName(
              tagName: 'audio',
              onElementCreated: (element) {
                final audio = element as dynamic;
                audio.src = url;
                audio.controls = true;
                audio.preload = 'metadata';
                audio.style.width = '100%';
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WebDocumentTile extends StatelessWidget {
  const _WebDocumentTile({
    required this.attachment,
    required this.objectUrl,
    this.note,
  });

  final ChatAttachment attachment;
  final String objectUrl;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = attachment.sizeBytes == null
        ? ''
        : _formatBytes(attachment.sizeBytes!);
    final extension = mediaExtensionOf(attachment.originalFilename);
    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          downloadMediaObjectUrl(objectUrl, attachment.originalFilename);
        },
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
                child: Icon(
                  _documentIcon(extension),
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      attachment.originalFilename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text(
                      [
                        if (extension.isNotEmpty) extension.toUpperCase(),
                        if (size.isNotEmpty) size,
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (note != null)
                      Text(
                        note!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.download_outlined,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _documentIcon(String extension) {
    switch (extension) {
      case 'pdf':
        return Icons.picture_as_pdf_outlined;
      case 'zip':
        return Icons.folder_zip_outlined;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart_outlined;
      case 'ppt':
      case 'pptx':
        return Icons.slideshow_outlined;
      default:
        return Icons.description_outlined;
    }
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(bytes < 10 * 1024 ? 1 : 1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
