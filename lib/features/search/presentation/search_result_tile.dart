import 'package:material_ui/material_ui.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../../data/db/enums.dart';
import '../../conversation/domain/message_text_utils.dart';
import '../domain/highlight.dart';
import '../domain/search_formatters.dart';
import '../domain/search_models.dart';

class SearchResultTile extends StatelessWidget {
  const SearchResultTile({
    super.key,
    required this.hit,
    required this.terms,
    required this.showConversation,
    required this.onTap,
  });

  final SearchHit hit;
  final List<String> terms;
  final bool showConversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final bodyStyle = theme.textTheme.bodyMedium;
    final matchStyle = bodyStyle?.copyWith(
      fontWeight: FontWeight.w700,
      color: scheme.onTertiaryContainer,
      backgroundColor: scheme.tertiaryContainer,
    );

    final segments = buildExcerpt(hit.body, terms);
    final icon = _mediaIcon(hit.mediaKind);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    showConversation ? hit.conversationTitle : (hit.sender ?? 'System'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary),
                  ),
                ),
                const SizedBox(width: 8),
                Text('${formatShortDate(hit.sentAt)}, ${formatClock(hit.sentAt)}', style: muted),
              ],
            ),
            if (showConversation && hit.sender != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(hit.sender!, style: theme.textTheme.labelLarge),
              ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6, top: 2),
                    child: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
                  ),
                Expanded(
                  child: segments.isEmpty
                      ? Text(_fallback(hit), style: muted?.copyWith(fontStyle: FontStyle.italic))
                      : Text.rich(
                          TextSpan(
                            style: bodyStyle,
                            children: [
                              for (final s in segments)
                                TextSpan(text: s.text, style: s.match ? matchStyle : null),
                            ],
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textDirection: isRtlText(hit.body) ? TextDirection.rtl : TextDirection.ltr,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static IconData? _mediaIcon(MediaKind? kind) {
    switch (kind) {
      case null:
        return null;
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
        return Icons.attach_file;
    }
  }

  static String _fallback(SearchHit hit) {
    switch (hit.mediaKind) {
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
        return hit.kind == MessageKind.deleted ? 'This message was deleted' : 'Empty message';
    }
  }
}
