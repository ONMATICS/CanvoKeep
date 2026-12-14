import '../../../data/storage/private_storage.dart';
import '../domain/conversation_stats.dart';

class StorageUsageService {
  StorageUsageService(PrivateStorage storage);

  Future<StorageBreakdown> breakdown(int conversationId) async =>
      StorageBreakdown.empty;
}
