import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/conversation/application/conversation_view.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/conversation/presentation/widgets/message_bubble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget host(String body) {
    final sentAt = DateTime.utc(2026, 1, 1);
    return MaterialApp(
      home: Scaffold(
        body: MessageBubble(
          row: MessageRow(
            message: ChatMessage(
              id: 1,
              conversationId: 1,
              seq: 0,
              sentAt: sentAt,
              kind: MessageKind.text,
              body: body,
            ),
            showDate: false,
            startsGroup: true,
          ),
          isOwn: true,
          maxWidth: 300,
        ),
      ),
    );
  }

  testWidgets('a bubble containing one emoji has no colored fill', (
    tester,
  ) async {
    await tester.pumpWidget(host(String.fromCharCode(0x1F600)));

    final bubble = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byType(MessageBubble),
            matching: find.byType(Material),
          ),
        )
        .first;
    expect(bubble.color, Colors.transparent);
  });

  testWidgets('text beside an emoji keeps the normal bubble fill', (
    tester,
  ) async {
    await tester.pumpWidget(host('Hello ${String.fromCharCode(0x1F600)}'));

    final bubble = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byType(MessageBubble),
            matching: find.byType(Material),
          ),
        )
        .first;
    expect(bubble.color, isNot(Colors.transparent));
  });
}
