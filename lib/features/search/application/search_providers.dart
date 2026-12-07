import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/message_navigation_repository.dart';
import '../../../data/repositories/search_repository.dart';
import '../../chats/domain/chat_list_item.dart';

final searchRepositoryProvider = Provider<SearchRepository>(
  (ref) => SearchRepository(ref.watch(appDatabaseProvider)),
);

final messageNavigationRepositoryProvider = Provider<MessageNavigationRepository>(
  (ref) => MessageNavigationRepository(ref.watch(appDatabaseProvider)),
);

final searchDebounceProvider = Provider<Duration>((ref) => const Duration(milliseconds: 300));

final searchConversationsProvider = FutureProvider.autoDispose<List<ChatListItem>>(
  (ref) => ref.watch(conversationRepositoryProvider).watchChats().first,
);
