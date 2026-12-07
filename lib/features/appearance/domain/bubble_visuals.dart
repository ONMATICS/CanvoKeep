import 'package:material_ui/material_ui.dart';

import '../../settings/domain/app_settings.dart';
import 'chat_palette.dart';

class BubbleVisuals {
  const BubbleVisuals({
    required this.background,
    required this.foreground,
    required this.radius,
    required this.textScale,
    required this.customized,
  });

  final Color background;
  final Color foreground;
  final double radius;
  final double textScale;
  final bool customized;

  factory BubbleVisuals.resolve({
    required ChatColors colors,
    required bool isOwn,
    required BubbleShape shape,
    required MessageTextSize textSize,
  }) {
    return BubbleVisuals(
      background: isOwn ? colors.outgoingBubble : colors.incomingBubble,
      foreground: isOwn ? colors.outgoingText : colors.incomingText,
      radius: shape.radius,
      textScale: textSize.scale,
      customized: isOwn ? colors.outgoingCustomized : colors.incomingCustomized,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BubbleVisuals &&
      other.background == background &&
      other.foreground == foreground &&
      other.radius == radius &&
      other.textScale == textScale &&
      other.customized == customized;

  @override
  int get hashCode =>
      Object.hash(background, foreground, radius, textScale, customized);
}
