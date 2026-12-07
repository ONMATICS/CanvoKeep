import 'package:chat_archive/features/appearance/domain/bubble_visuals.dart';
import 'package:chat_archive/features/appearance/domain/chat_palette.dart';
import 'package:chat_archive/features/appearance/domain/conversation_appearance.dart';
import 'package:chat_archive/features/settings/domain/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('text on every bubble colour is readable in light and dark mode', () {
    for (final option in bubbleColors) {
      for (final brightness in Brightness.values) {
        final background = option.forBrightness(brightness);
        final ratio = contrastRatio(readableOn(background), background);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${option.id} ${brightness.name}',
        );
      }
    }
  });

  test('palette ids are unique and backgrounds differ between modes', () {
    expect(bubbleColors.map((c) => c.id).toSet().length, bubbleColors.length);
    expect(
      chatBackgrounds.map((c) => c.id).toSet().length,
      chatBackgrounds.length,
    );
    for (final option in chatBackgrounds) {
      expect(
        option.light.computeLuminance(),
        greaterThan(option.dark.computeLuminance()),
        reason: option.id,
      );
    }
  });

  test('readableOn picks dark text on light colours and light text on dark colours', () {
    expect(readableOn(const Color(0xFFFFFFFF)), isNot(const Color(0xFFFFFFFF)));
    expect(readableOn(const Color(0xFF000000)), const Color(0xFFFFFFFF));
    expect(
      contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 0.01),
    );
  });

  group('resolveChatColors', () {
    final light = ColorScheme.fromSeed(seedColor: Colors.teal);
    final dark = ColorScheme.fromSeed(
      seedColor: Colors.teal,
      brightness: Brightness.dark,
    );

    test('the default appearance uses the WhatsApp wallpaper palette', () {
      final colors = resolveChatColors(const ConversationAppearance(), light);

      expect(colors.background, backgroundById('whatsapp')!.light);
      expect(colors.incomingBubble, const Color(0xFFFFFFFF));
      expect(colors.outgoingBubble, const Color(0xFFD9FDD3));
      expect(colors.incomingCustomized, isFalse);
      expect(colors.outgoingCustomized, isFalse);
    });

    test('custom choices follow the brightness of the theme', () {
      const appearance = ConversationAppearance(
        backgroundId: 'sage',
        incomingId: 'sky',
        outgoingId: 'rose',
      );

      final inLight = resolveChatColors(appearance, light);
      final inDark = resolveChatColors(appearance, dark);

      expect(inLight.background, backgroundById('sage')!.light);
      expect(inDark.background, backgroundById('sage')!.dark);
      expect(inLight.incomingBubble, bubbleColorById('sky')!.light);
      expect(inDark.outgoingBubble, bubbleColorById('rose')!.dark);
      expect(inLight.incomingCustomized, isTrue);
      expect(
        contrastRatio(inLight.outgoingText, inLight.outgoingBubble),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(inDark.incomingText, inDark.incomingBubble),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('unknown ids are ignored', () {
      final colors = resolveChatColors(
        const ConversationAppearance(backgroundId: 'nope'),
        light,
      );

      expect(colors.background, backgroundById('whatsapp')!.light);
    });

    test('WhatsApp wallpaper is bundled and used for the default chat', () {
      expect(
        wallpaperAssetForBackground(null),
        'assets/chat_wallpapers/whatsapp_default.jpg',
      );
      expect(
        backgroundById('whatsapp')!.wallpaperAsset,
        wallpaperAssetForBackground(null),
      );
      expect(wallpaperAssetForBackground('sand'), isNull);
    });

    testWidgets('WhatsApp wallpaper is available offline', (tester) async {
      final image = await rootBundle.load(
        'assets/chat_wallpapers/whatsapp_default.jpg',
      );

      expect(image.lengthInBytes, greaterThan(1000));
      expect(
        image.buffer
            .asUint8List(image.offsetInBytes, image.lengthInBytes)
            .take(2),
        [0xFF, 0xD8],
      );
    });
  });

  group('BubbleVisuals', () {
    test('combine colours, shape and text size per side', () {
      final colors = resolveChatColors(
        const ConversationAppearance(outgoingId: 'mint'),
        ColorScheme.fromSeed(seedColor: Colors.teal),
      );

      final own = BubbleVisuals.resolve(
        colors: colors,
        isOwn: true,
        shape: BubbleShape.square,
        textSize: MessageTextSize.large,
      );
      final other = BubbleVisuals.resolve(
        colors: colors,
        isOwn: false,
        shape: BubbleShape.square,
        textSize: MessageTextSize.large,
      );

      expect(own.background, bubbleColorById('mint')!.light);
      expect(own.customized, isTrue);
      expect(other.customized, isFalse);
      expect(own.radius, BubbleShape.square.radius);
      expect(own.textScale, MessageTextSize.large.scale);
    });
  });
}
