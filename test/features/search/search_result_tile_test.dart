import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/search/domain/search_models.dart';
import 'package:chat_archive/features/search/presentation/search_result_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SearchHit hit({String body = 'Hello world, meeting tomorrow', MediaKind? media, MessageKind kind = MessageKind.text}) {
    return SearchHit(
      messageId: 1,
      conversationId: 2,
      conversationTitle: 'Family',
      sender: 'Sam',
      sentAt: DateTime.utc(2026, 3, 1, 15, 5),
      body: body,
      kind: kind,
      mediaKind: media,
    );
  }

  Future<void> pump(WidgetTester tester, SearchHit h, {bool showConversation = true, VoidCallback? onTap, List<String> terms = const ['meeting']}) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SearchResultTile(hit: h, terms: terms, showConversation: showConversation, onTap: onTap ?? () {}),
      ),
    ));
  }

  testWidgets('shows conversation, sender, date and a highlighted match', (tester) async {
    await pump(tester, hit());

    expect(find.text('Family'), findsOneWidget);
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('1 Mar 2026, 3:05 PM'), findsOneWidget);

    final rich = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere((w) => w.text.toPlainText().contains('Hello world'));
    final matched = <String>[];
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.style?.fontWeight == FontWeight.w700) matched.add(span.text ?? '');
      return true;
    });
    expect(matched, ['meeting']);
  });

  testWidgets('inside one conversation the sender replaces the conversation name', (tester) async {
    await pump(tester, hit(), showConversation: false);

    expect(find.text('Family'), findsNothing);
    expect(find.text('Sam'), findsOneWidget);
  });

  testWidgets('tapping a result calls back', (tester) async {
    var taps = 0;
    await pump(tester, hit(), onTap: () => taps++);

    await tester.tap(find.byType(SearchResultTile));

    expect(taps, 1);
  });

  testWidgets('attachment-only messages describe the attachment', (tester) async {
    await pump(tester, hit(body: '', media: MediaKind.image), terms: const []);

    expect(find.text('Photo'), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
  });

  testWidgets('renders right-to-left text', (tester) async {
    await pump(tester, hit(body: 'سلام دوست عزیز'), terms: const ['سلام']);

    final rich = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere((w) => w.text.toPlainText().contains('دوست'));
    expect(rich.textDirection, TextDirection.rtl);
  });
}
