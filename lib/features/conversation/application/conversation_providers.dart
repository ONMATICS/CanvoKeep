import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/conversation_details_repository.dart';
import '../../../data/repositories/message_repository.dart';
import '../../../data/repositories/reading_position_repository.dart';
import '../domain/conversation_details.dart';
import 'thumbnail_service.dart';

final conversationTitleProvider = FutureProvider.autoDispose.family<String?, int>(
  (ref, id) => ref.watch(conversationRepositoryProvider).titleOf(id),
);

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => MessageRepository(ref.watch(appDatabaseProvider)),
);

final readingPositionRepositoryProvider = Provider<ReadingPositionRepository>(
  (ref) => ReadingPositionRepository(ref.watch(appDatabaseProvider)),
);

final conversationDetailsRepositoryProvider = Provider<ConversationDetailsRepository>(
  (ref) => ConversationDetailsRepository(ref.watch(appDatabaseProvider)),
);

final thumbnailServiceProvider = Provider<ThumbnailService>(
  (ref) => ThumbnailService(
    storage: ref.watch(privateStorageProvider),
    messages: ref.watch(messageRepositoryProvider),
  ),
);

final conversationDetailsProvider =
    FutureProvider.autoDispose.family<ConversationDetails?, int>(
  (ref, id) => ref.watch(conversationDetailsRepositoryProvider).load(id),
);

final conversationSendersProvider =
    FutureProvider.autoDispose.family<List<SenderCount>, int>(
  (ref, id) => ref.watch(conversationDetailsRepositoryProvider).senders(id),
);

final conversationOwnerProvider = StreamProvider.autoDispose.family<String?, int>(
  (ref, id) => ref.watch(conversationDetailsRepositoryProvider).watchOwner(id),
);
