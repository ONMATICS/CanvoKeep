import 'package:material_ui/material_ui.dart';

import 'conversation_appearance.dart';

class PaletteColor {
  const PaletteColor(
    this.id,
    this.label,
    this.light,
    this.dark, {
    this.wallpaperAsset,
  });

  final String id;
  final String label;
  final Color light;
  final Color dark;
  final String? wallpaperAsset;

  Color forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

const chatBackgrounds = [
  PaletteColor(
    'whatsapp',
    'WhatsApp',
    Color(0xFFFCFAF4),
    Color(0xFF111B21),
    wallpaperAsset: 'assets/chat_wallpapers/whatsapp_default.jpg',
  ),
  PaletteColor('sand', 'Sand', Color(0xFFF3EEE3), Color(0xFF1F1D18)),
  PaletteColor('mist', 'Mist', Color(0xFFE9EFF3), Color(0xFF1A2026)),
  PaletteColor('sage', 'Sage', Color(0xFFE6EEE6), Color(0xFF19211B)),
  PaletteColor('blush', 'Blush', Color(0xFFF5E9EC), Color(0xFF261C1F)),
  PaletteColor('sky', 'Sky', Color(0xFFE3EEF9), Color(0xFF172230)),
  PaletteColor('lavender', 'Lavender', Color(0xFFEEE9F6), Color(0xFF211D2B)),
  PaletteColor('stone', 'Stone', Color(0xFFEAEAEA), Color(0xFF1C1C1C)),
  PaletteColor('ink', 'Ink', Color(0xFFD9DEE6), Color(0xFF0F1216)),
];

const bubbleColors = [
  PaletteColor('mint', 'Mint', Color(0xFFC9F0DC), Color(0xFF1F5C45)),
  PaletteColor('sky', 'Sky', Color(0xFFC7E1FA), Color(0xFF1F4B78)),
  PaletteColor('lilac', 'Lilac', Color(0xFFDCD2F7), Color(0xFF453A7A)),
  PaletteColor('peach', 'Peach', Color(0xFFFAD9C3), Color(0xFF7A4528)),
  PaletteColor('rose', 'Rose', Color(0xFFF8CFDA), Color(0xFF7A2E45)),
  PaletteColor('sun', 'Sun', Color(0xFFF7E7A6), Color(0xFF6B5A12)),
  PaletteColor('slate', 'Slate', Color(0xFFD5DBE3), Color(0xFF3A4452)),
  PaletteColor('white', 'Neutral', Color(0xFFFFFFFF), Color(0xFF2A2A2A)),
  PaletteColor('ink', 'Ink', Color(0xFF2B3340), Color(0xFF11151B)),
];

PaletteColor? backgroundById(String? id) => _find(chatBackgrounds, id);

String? wallpaperAssetForBackground(String? id) =>
    (id == null ? backgroundById('whatsapp') : backgroundById(id))
        ?.wallpaperAsset;

PaletteColor? bubbleColorById(String? id) => _find(bubbleColors, id);

PaletteColor? _find(List<PaletteColor> options, String? id) {
  if (id == null) return null;
  for (final option in options) {
    if (option.id == id) return option;
  }
  return null;
}

const _darkText = Color(0xFF101010);
const _lightText = Color(0xFFFFFFFF);

Color readableOn(Color background) {
  return contrastRatio(_darkText, background) >=
          contrastRatio(_lightText, background)
      ? _darkText
      : _lightText;
}

double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

class ChatColors {
  const ChatColors({
    required this.background,
    required this.incomingBubble,
    required this.incomingText,
    required this.outgoingBubble,
    required this.outgoingText,
    required this.incomingCustomized,
    required this.outgoingCustomized,
  });

  final Color background;
  final Color incomingBubble;
  final Color incomingText;
  final Color outgoingBubble;
  final Color outgoingText;
  final bool incomingCustomized;
  final bool outgoingCustomized;
}

ChatColors resolveChatColors(
  ConversationAppearance appearance,
  ColorScheme scheme,
) {
  final brightness = scheme.brightness;
  final background =
      backgroundById(appearance.backgroundId) ?? backgroundById('whatsapp');
  final incoming = bubbleColorById(appearance.incomingId);
  final outgoing = bubbleColorById(appearance.outgoingId);

  final incomingColor =
      incoming?.forBrightness(brightness) ??
      (brightness == Brightness.light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF202C33));
  final outgoingColor =
      outgoing?.forBrightness(brightness) ??
      (brightness == Brightness.light
          ? const Color(0xFFD9FDD3)
          : const Color(0xFF005C4B));

  return ChatColors(
    background: background!.forBrightness(brightness),
    incomingBubble: incomingColor,
    incomingText: incoming == null
        ? (brightness == Brightness.light
              ? const Color(0xFF111B21)
              : const Color(0xFFE9EDEF))
        : readableOn(incomingColor),
    outgoingBubble: outgoingColor,
    outgoingText: outgoing == null
        ? (brightness == Brightness.light
              ? const Color(0xFF111B21)
              : const Color(0xFFE9EDEF))
        : readableOn(outgoingColor),
    incomingCustomized: incoming != null,
    outgoingCustomized: outgoing != null,
  );
}
