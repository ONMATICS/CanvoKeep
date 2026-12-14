abstract class BlobStore {
  Future<void> write(String key, List<int> bytes);
  Future<List<int>?> read(String key);
  Future<void> delete(String key);
  Future<void> deleteConversation(int conversationId);
  Future<bool> exists(String key);
  Future<List<String>> list({int? conversationId});
  Future<int> calculateUsage({int? conversationId});
  Future<void> cleanupOrphans(Set<int> validConversationIds);
}
