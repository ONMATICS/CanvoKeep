import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/chat_formatters.dart';
import '../../../../data/db/enums.dart';
import '../../../appearance/domain/bubble_visuals.dart';
import '../../application/conversation_view.dart';
import '../../domain/message_text_utils.dart';
import 'attachment_view.dart';
import 'link_launcher.dart';
import 'message_text.dart';
import 'sender_color.dart';
import 'whatsapp_emoji_renderer.dart';

const _timeSpacerWidth = 58.0;

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.row,
    required this.isOwn,
    required this.maxWidth,
    this.showSenderName = false,
    this.highlighted = false,
    this.bookmarked = false,
    this.onLongPress,
    this.visuals,
  });

  final MessageRow row;
  final bool isOwn;
  final double maxWidth;
  final bool showSenderName;
  final bool highlighted;
  final bool bookmarked;
  final VoidCallback? onLongPress;
  final BubbleVisuals? visuals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final message = row.message;
    final attachment = message.attachment;
    final hasText =
        message.body.isNotEmpty && message.kind != MessageKind.deleted;
    final emojiOnly =
        hasText && attachment == null && isSingleEmojiMessage(message.body);
    final isDeleted = message.kind == MessageKind.deleted;
    final sender = message.sender;
    final showSender =
        showSenderName &&
        row.startsGroup &&
        !isOwn &&
        sender != null &&
        sender.isNotEmpty;

    final baseColor =
        visuals?.background ??
        (isOwn ? scheme.primaryContainer : scheme.surface);
    final background = highlighted
        ? Color.alphaBlend(scheme.tertiary.withAlpha(90), baseColor)
        : baseColor;
    final foreground =
        visuals?.foreground ??
        (isOwn ? scheme.onPrimaryContainer : scheme.onSurface);
    final muted = foreground.withAlpha(150);
    final baseFontSize = theme.textTheme.bodyLarge?.fontSize ?? 16;
    final textStyle = theme.textTheme.bodyLarge?.copyWith(
      color: foreground,
      height: 1.3,
      fontSize: baseFontSize * (visuals?.textScale ?? 1.0),
    );
    final timeStyle = theme.textTheme.labelSmall?.copyWith(
      color: muted,
      fontSize: 11,
    );
    final time = formatClock(message.sentAt);

    final cornerRadius = visuals?.radius ?? 12.0;
    final tail = Radius.circular(cornerRadius < 4 ? cornerRadius : 4);
    final round = Radius.circular(cornerRadius);
    final radius = BorderRadius.only(
      topLeft: (!isOwn && row.startsGroup) ? tail : round,
      topRight: (isOwn && row.startsGroup) ? tail : round,
      bottomLeft: round,
      bottomRight: round,
    );

    final children = <Widget>[
      if (showSender)
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(
            sender,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: senderColor(sender, theme.brightness),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (attachment != null)
        Padding(
          padding: EdgeInsets.only(bottom: hasText ? 6 : 2),
          child: AttachmentView(
            conversationId: message.conversationId,
            attachment: attachment,
          ),
        ),
      if (isDeleted)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block, size: 16, color: muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'This message was deleted',
                style: textStyle?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: muted,
                ),
              ),
            ),
          ],
        )
      else if (hasText)
        _TextWithTime(
          text: message.body,
          time: time,
          bookmarked: bookmarked,
          textStyle: textStyle,
          timeStyle: timeStyle,
          linkColor: (visuals?.customized ?? false)
              ? foreground
              : (isOwn ? scheme.primary : scheme.tertiary),
          onOpenLink: (url) => openLinkWithConfirmation(context, url),
        ),
      if (!hasText || isDeleted)
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _TimeLabel(
              time: time,
              style: timeStyle,
              bookmarked: bookmarked,
              color: muted,
            ),
          ),
        ),
    ];

    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: emojiOnly && !highlighted ? Colors.transparent : background,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onLongPress: onLongPress,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                attachment != null ? 6 : 10,
                6,
                attachment != null ? 6 : 10,
                5,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TextWithTime extends StatelessWidget {
  const _TextWithTime({
    required this.text,
    required this.time,
    required this.bookmarked,
    required this.textStyle,
    required this.timeStyle,
    required this.linkColor,
    required this.onOpenLink,
  });

  final String text;
  final String time;
  final bool bookmarked;
  final TextStyle? textStyle;
  final TextStyle? timeStyle;
  final Color linkColor;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final direction = isRtlText(text) ? TextDirection.rtl : TextDirection.ltr;

    return Directionality(
      textDirection: direction,
      child: Stack(
        children: [
          MessageText(
            text: text,
            style: textStyle,
            linkColor: linkColor,
            onOpenLink: onOpenLink,
            trailing: _timeSpacerWidth + (bookmarked ? 16 : 0),
          ),
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: _TimeLabel(
              time: time,
              style: timeStyle,
              bookmarked: bookmarked,
              color: timeStyle?.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeLabel extends StatelessWidget {
  const _TimeLabel({
    required this.time,
    required this.style,
    required this.bookmarked,
    this.color,
  });

  final String time;
  final TextStyle? style;
  final bool bookmarked;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (bookmarked) ...[
          Icon(
            Icons.bookmark,
            size: 13,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 3),
        ],
        Text(time, style: style),
      ],
    );
  }
}
