import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/conversation/application/conversation_view.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/conversation/presentation/widgets/message_bubble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host({required bool group}) {
  final message = ChatMessage(
    id: 1,
    conversationId: 1,
    seq: 0,
    sentAt: DateTime.utc(2026, 1, 1),
    sender: 'Participant',
    kind: MessageKind.text,
    body: 'Hello',
  );
  return MaterialApp(
    home: Scaffold(
      body: MessageBubble(
        row: MessageRow(message: message, showDate: false, startsGroup: true),
        isOwn: false,
        maxWidth: 300,
        showSenderName: group,
      ),
    ),
  );
}

void main() {
  testWidgets('private conversations never show sender names', (tester) async {
    await tester.pumpWidget(_host(group: false));

    expect(find.text('Participant'), findsNothing);
  });

  testWidgets('group conversations show incoming sender names', (tester) async {
    await tester.pumpWidget(_host(group: true));

    expect(find.text('Participant'), findsOneWidget);
  });
}
