import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';
import '../data/repositories/conversation_repository.dart';
import '../data/repositories/import_repository.dart';
import '../data/storage/private_storage.dart';
import '../features/import/application/import_service.dart';

final privateStorageProvider = Provider<PrivateStorage>(
  (ref) => throw UnimplementedError(
    'privateStorageProvider must be overridden in main()',
  ),
);

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final storage = ref.watch(privateStorageProvider);
  final database = AppDatabase(openAppDatabase(storage.root.path));
  ref.onDispose(database.close);
  return database;
});

final importRepositoryProvider = Provider<ImportRepository>(
  (ref) => ImportRepository(ref.watch(appDatabaseProvider)),
);

final conversationRepositoryProvider = Provider<ConversationRepository>(
  (ref) => ConversationRepository(ref.watch(appDatabaseProvider)),
);

final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(
    repository: ref.watch(importRepositoryProvider),
    storage: ref.watch(privateStorageProvider),
  ),
);

final appInitializationProvider = FutureProvider<void>(
  (ref) => ref.read(importServiceProvider).recoverInterrupted(),
);
