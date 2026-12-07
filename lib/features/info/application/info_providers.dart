import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/conversation_stats_repository.dart';
import '../domain/conversation_stats.dart';
import 'storage_usage_service.dart';

final conversationStatsRepositoryProvider =
    Provider<ConversationStatsRepository>(
      (ref) => ConversationStatsRepository(ref.watch(appDatabaseProvider)),
    );

final storageUsageServiceProvider = Provider<StorageUsageService>(
  (ref) => StorageUsageService(ref.watch(privateStorageProvider)),
);

final conversationStatsProvider = FutureProvider.autoDispose
    .family<ConversationStats, int>(
      (ref, id) => ref.watch(conversationStatsRepositoryProvider).load(id),
    );

final conversationStorageProvider = FutureProvider.autoDispose
    .family<StorageBreakdown, int>(
      (ref, id) => ref.watch(storageUsageServiceProvider).breakdown(id),
    );
