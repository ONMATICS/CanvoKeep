import 'dart:convert';

import 'package:chat_archive/features/conversation/presentation/widgets/message_text.dart';
import 'package:chat_archive/features/conversation/presentation/widgets/whatsapp_emoji_renderer.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _widgetEmojiMap = WhatsAppEmojiSequenceMap.fromJson('''
{"sequences":{
  "1F600":"u1F600",
  "1F602":"u1F602",
  "1F44D":"u1F44D",
  "1F44D-1F3FD":"glyph01965",
  "1F468-200D-1F469-200D-1F467":"glyph02018",
  "1F1FA-1F1F8":"uFE4E6",
  "31-20E3":"uFE82E",
  "23-20E3":"uFE82C"
}}
''');

void main() {
  const family = '👨‍👩‍👧';
  const unsupportedEmoji18 = '😀‍🫹';

  Future<void> pumpMessage(
    WidgetTester tester,
    String text, {
    ThemeData? theme,
    double width = 320,
    ValueChanged<String>? onOpenLink,
    TextStyle? style,
    WhatsAppEmojiSequenceMap? emojiMap,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: MessageText(
                text: text,
                style: style ?? const TextStyle(fontSize: 18, height: 1.3),
                linkColor: Colors.blue,
                onOpenLink: onOpenLink ?? (_) {},
                emojiMap: emojiMap ?? _widgetEmojiMap,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  List<Image> emojiImages(WidgetTester tester) =>
      tester.widgetList<Image>(find.byType(Image)).toList();

  String imageAsset(Image image) {
    var provider = image.image;
    while (provider is ResizeImage) {
      provider = provider.imageProvider;
    }
    return (provider as ExactAssetImage).assetName;
  }

  test(
    'parses a longest complete grapheme match and preserves unsupported text',
    () {
      final map = WhatsAppEmojiSequenceMap.fromJson(
        jsonEncode({
          'sequences': {
            '1F44D': 'u1F44D',
            '1F44D-1F3FD': 'glyph01965',
            '1F468-200D-1F469-200D-1F467': 'glyph02018',
          },
        }),
      );

      expect(map.glyphForGrapheme('👍🏽'), 'glyph01965');
      expect(map.tokenize(family).single.glyph, 'glyph02018');
      expect(map.tokenize(unsupportedEmoji18).single.text, unsupportedEmoji18);
      expect(map.glyphForGrapheme('👍🏽‍🫹'), isNull);
    },
  );

  test('identifies a single emoji grapheme without matching nearby text', () {
    expect(isSingleEmojiMessage(String.fromCharCode(0x1F600)), isTrue);
    expect(isSingleEmojiMessage('❤️'), isTrue);
    expect(isSingleEmojiMessage('👨‍👩‍👧'), isTrue);
    expect(isSingleEmojiMessage('1️⃣'), isTrue);
    expect(isSingleEmojiMessage('hello 😀'), isFalse);
    expect(isSingleEmojiMessage('😀 😀'), isFalse);
    expect(isSingleEmojiMessage('1'), isFalse);
  });

  testWidgets('plain text stays text and does not create images', (
    tester,
  ) async {
    await pumpMessage(tester, 'A plain archived message.');

    expect(emojiImages(tester), isEmpty);
    expect(find.text('A plain archived message.'), findsOneWidget);
  });

  testWidgets('one emoji uses its bundled WhatsApp PNG', (tester) async {
    await pumpMessage(tester, '😀');

    expect(emojiImages(tester), hasLength(1));
    expect(emojiImages(tester).single.width, closeTo(18 * 2.8, 0.01));
    expect(
      imageAsset(emojiImages(tester).single),
      'assets/whatsapp_emoji/u1F600.png',
    );
  });

  testWidgets('multiple emojis and emojis between words render inline', (
    tester,
  ) async {
    await pumpMessage(tester, 'Hello 😀😂 there');

    expect(emojiImages(tester), hasLength(2));
    expect(emojiImages(tester).first.width, closeTo(18 * 1.45, 0.01));
    final paragraph = tester.widget<RichText>(find.byType(RichText).first);
    expect(paragraph.text.toPlainText(), contains('Hello '));
    expect(paragraph.text.toPlainText(), contains(' there'));
    final widgetSpans = <WidgetSpan>[];
    void collectSpans(InlineSpan span) {
      if (span is WidgetSpan) widgetSpans.add(span);
      if (span is TextSpan) {
        for (final child in span.children ?? const <InlineSpan>[]) {
          collectSpans(child);
        }
      }
    }

    collectSpans(paragraph.text);
    final emojiSpan = widgetSpans.first;
    expect(emojiSpan.alignment, PlaceholderAlignment.middle);
  });

  testWidgets('emoji-only messages scale down as the emoji count grows', (
    tester,
  ) async {
    await pumpMessage(
      tester,
      String.fromCharCode(0x1F600) + String.fromCharCode(0x1F602),
    );
    final twoEmojiSize = emojiImages(tester).first.width;

    await pumpMessage(
      tester,
      String.fromCharCode(0x1F600) +
          String.fromCharCode(0x1F602) +
          String.fromCharCode(0x1F600),
    );
    final threeEmojiSize = emojiImages(tester).first.width;

    expect(twoEmojiSize, closeTo(18 * 2.1, 0.01));
    expect(threeEmojiSize, closeTo(18 * 1.7, 0.01));
    expect(threeEmojiSize!, lessThan(twoEmojiSize!));
  });

  testWidgets('skin tone and family sequences each use one complete image', (
    tester,
  ) async {
    await pumpMessage(tester, '👍🏽 $family');

    expect(emojiImages(tester), hasLength(2));
    expect(
      imageAsset(emojiImages(tester)[0]),
      'assets/whatsapp_emoji/glyph01965.png',
    );
    expect(
      imageAsset(emojiImages(tester)[1]),
      'assets/whatsapp_emoji/glyph02018.png',
    );
  });

  testWidgets(
    'flags, keycaps, and ZWJ sequences are matched as whole graphemes',
    (tester) async {
      await pumpMessage(tester, '🇺🇸 1️⃣ #️⃣ 👨‍👩‍👧');

      expect(emojiImages(tester), hasLength(4));
      expect(
        imageAsset(emojiImages(tester)[0]),
        'assets/whatsapp_emoji/uFE4E6.png',
      );
      expect(
        imageAsset(emojiImages(tester)[1]),
        'assets/whatsapp_emoji/uFE82E.png',
      );
      expect(
        imageAsset(emojiImages(tester)[2]),
        'assets/whatsapp_emoji/uFE82C.png',
      );
      expect(
        imageAsset(emojiImages(tester)[3]),
        'assets/whatsapp_emoji/glyph02018.png',
      );
    },
  );

  testWidgets('an unsupported sequence remains platform text as a whole', (
    tester,
  ) async {
    await pumpMessage(tester, unsupportedEmoji18);

    expect(emojiImages(tester), isEmpty);
    final paragraph = tester.widget<RichText>(find.byType(RichText).first);
    expect(paragraph.text.toPlainText(), contains(unsupportedEmoji18));
  });

  testWidgets(
    'links remain clickable when their text contains supported emojis',
    (tester) async {
      String? opened;
      await pumpMessage(
        tester,
        'Open https://example.com/😀 now',
        onOpenLink: (url) => opened = url,
      );

      expect(emojiImages(tester), hasLength(1));
      await tester.tap(find.byType(Image).first);
      expect(opened, 'https://example.com/😀');

      final paragraph = tester.widget<RichText>(find.byType(RichText).first);
      var hasClickableText = false;
      paragraph.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer != null) {
          hasClickableText = true;
        }
        return true;
      });
      expect(hasClickableText, isTrue);
    },
  );

  testWidgets('emoji and text wrap inside a narrow message width', (
    tester,
  ) async {
    await pumpMessage(
      tester,
      'Words 😀 between 😂 wrapped lines ' * 4,
      width: 100,
    );

    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    expect(paragraph.size.height, greaterThan(30));
    expect(emojiImages(tester).length, greaterThan(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('light and dark themes retain styled text and emoji artwork', (
    tester,
  ) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final color = brightness == Brightness.light
          ? Colors.black
          : Colors.white;
      await pumpMessage(
        tester,
        'Theme 😀',
        theme: ThemeData(brightness: brightness),
        style: TextStyle(fontSize: 18, color: color),
      );
      expect(emojiImages(tester), hasLength(1));
      final paragraph = tester.widget<RichText>(find.byType(RichText).first);
      expect((paragraph.text as TextSpan).style?.color, color);
    }
  });

  testWidgets('the bundled mapping and PNG are available offline', (
    tester,
  ) async {
    late final Map<String, dynamic> decoded;
    late final ByteData png;
    late final WhatsAppEmojiSequenceMap actualMap;
    await tester.runAsync(() async {
      final mappingData = await rootBundle.load(whatsappEmojiMappingAsset);
      final mappingBytes = mappingData.buffer.asUint8List(
        mappingData.offsetInBytes,
        mappingData.lengthInBytes,
      );
      decoded = jsonDecode(utf8.decode(mappingBytes)) as Map<String, dynamic>;
      actualMap = await WhatsAppEmojiSequenceMap.load();
      png = await rootBundle.load('assets/whatsapp_emoji/u1F600.png');
    });
    expect(decoded['sourceRelease'], '2.26.8.72-1');
    expect((decoded['sequences'] as Map).length, 3944);
    expect(actualMap.sequenceCount, 3944);

    expect(png.lengthInBytes, greaterThan(8));
    expect(
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes).take(8),
      [137, 80, 78, 71, 13, 10, 26, 10],
    );

    await pumpMessage(tester, '😀', emojiMap: actualMap);
    expect(emojiImages(tester), hasLength(1));
  });
}
