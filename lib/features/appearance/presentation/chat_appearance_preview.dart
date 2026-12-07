import 'package:material_ui/material_ui.dart';

import '../../settings/domain/app_settings.dart';
import '../domain/bubble_visuals.dart';
import '../domain/chat_palette.dart';

class PreviewMessage {
  const PreviewMessage(this.text, {required this.outgoing});

  final String text;
  final bool outgoing;
}

class ChatAppearancePreview extends StatelessWidget {
  const ChatAppearancePreview({
    super.key,
    required this.colors,
    required this.shape,
    required this.textSize,
    required this.messages,
    this.wallpaperAsset,
    this.wallpaperOpacity = 1,
  });

  final ChatColors colors;
  final BubbleShape shape;
  final MessageTextSize textSize;
  final List<PreviewMessage> messages;
  final String? wallpaperAsset;
  final double wallpaperOpacity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.background,
        image: wallpaperAsset == null
            ? null
            : DecorationImage(
                image: AssetImage(wallpaperAsset!),
                fit: BoxFit.cover,
                opacity: wallpaperOpacity,
              ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withAlpha(140),
        ),
      ),
      child: Column(
        children: [
          for (final message in messages)
            Align(
              alignment: message.outgoing
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: _PreviewBubble(
                text: message.text,
                visuals: BubbleVisuals.resolve(
                  colors: colors,
                  isOwn: message.outgoing,
                  shape: shape,
                  textSize: textSize,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble({required this.text, required this.visuals});

  final String text;
  final BubbleVisuals visuals;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyLarge;
    final baseFontSize = base?.fontSize ?? 16;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.7,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: visuals.background,
        borderRadius: BorderRadius.circular(visuals.radius),
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: base?.copyWith(
          color: visuals.foreground,
          fontSize: baseFontSize * visuals.textScale,
        ),
      ),
    );
  }
}
