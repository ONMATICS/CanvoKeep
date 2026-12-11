class _WebRoot {
  const _WebRoot(this.path);
  final String path;
}

class PrivateStorage {
  PrivateStorage(this.root);

  final _WebRoot root;

  static Future<PrivateStorage> open() async =>
      PrivateStorage(const _WebRoot('/canvokeep'));

  String relativeConversationDir(int id) => 'chats/$id';

  _WebRoot conversationDir(int id) =>
      _WebRoot('${root.path}/chats/$id');

  _WebRoot resolve(String relativePath) =>
      _WebRoot('${root.path}/$relativePath');

  Future<void> deleteConversation(int id) async {}

  Future<void> sweepOrphans(Set<int> validIds) async {}
}
