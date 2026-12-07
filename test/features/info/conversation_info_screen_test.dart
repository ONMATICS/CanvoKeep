import 'package:chat_archive/features/conversation/application/conversation_providers.dart';
import 'package:chat_archive/features/conversation/domain/conversation_details.dart';
import 'package:chat_archive/features/info/application/info_providers.dart';
import 'package:chat_archive/features/info/domain/conversation_stats.dart';
import 'package:chat_archive/features/info/presentation/conversation_info_screen.dart';
import 'package:chat_archive/core/utils/chat_formatters.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('message info values share one right-aligned line', (
    tester,
  ) async {
    const chatId = 1;
    final firstMessageAt = DateTime.utc(2020, 1, 2, 3, 4);
    final details = ConversationDetails(
      id: chatId,
      title: 'Archive',
      originalName: 'archive.txt',
      importedAt: DateTime.utc(2026, 1, 1),
      messageCount: 12345,
      firstMessageAt: firstMessageAt,
      lastMessageAt: firstMessageAt,
      availableMedia: 0,
      missingMedia: 0,
      omittedMedia: 0,
    );
    final fullDate = formatFullDate(firstMessageAt);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          conversationDetailsProvider.overrideWith((ref, id) async => details),
          conversationSendersProvider.overrideWith((ref, id) async => []),
          conversationOwnerProvider.overrideWith(
            (ref, id) => Stream.value(null),
          ),
          conversationStatsProvider.overrideWith(
            (ref, id) async => const ConversationStats(
              mediaCounts: {},
              missingMedia: 0,
              omittedMedia: 0,
              bookmarks: 0,
            ),
          ),
          conversationStorageProvider.overrideWith(
            (ref, id) async => StorageBreakdown.empty,
          ),
        ],
        child: const MaterialApp(
          home: ConversationInfoScreen(conversationId: chatId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final text in [formatCount(details.messageCount), fullDate]) {
      final value = tester.widget<Text>(find.text(text).first);
      expect(value.maxLines, 1);
      expect(value.overflow, TextOverflow.ellipsis);
      expect(value.softWrap, isFalse);
      expect(value.textAlign, TextAlign.end);
    }
  });
}
