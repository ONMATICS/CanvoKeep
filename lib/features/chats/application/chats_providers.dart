import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/conversation_repository.dart';
import '../../../data/repositories/import_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../domain/chat_list_item.dart';

class ChatSearchQuery extends Notifier<String> {
  @override
  String build() => '';

  void update(String value) => state = value;
}

final chatSearchQueryProvider = NotifierProvider<ChatSearchQuery, String>(ChatSearchQuery.new);

final chatListProvider = StreamProvider.autoDispose<List<ChatListItem>>((ref) {
  final query = ref.watch(chatSearchQueryProvider);
  return ref.watch(conversationRepositoryProvider).watchChats(query: query);
});

class ChatActions {
  ChatActions({
    required this._conversations,
    required this._imports,
    required this._storage,
  });

  final ConversationRepository _conversations;
  final ImportRepository _imports;
  final PrivateStorage _storage;

  Future<void> rename(int conversationId, String name) => _conversations.rename(conversationId, name);

  Future<void> delete(int conversationId) async {
    await _imports.deleteConversation(conversationId);
    await _storage.deleteConversation(conversationId);
  }
}

final chatActionsProvider = Provider<ChatActions>(
  (ref) => ChatActions(
    conversations: ref.watch(conversationRepositoryProvider),
    imports: ref.watch(importRepositoryProvider),
    storage: ref.watch(privateStorageProvider),
  ),
);
