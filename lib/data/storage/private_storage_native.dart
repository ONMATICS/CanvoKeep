import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class PrivateStorage {
  PrivateStorage(this.root);

  final Directory root;

  static Future<PrivateStorage> open() async =>
      PrivateStorage(await getApplicationSupportDirectory());

  String relativeConversationDir(int id) => p.posix.join('chats', '$id');

  Directory conversationDir(int id) =>
      Directory(p.join(root.path, 'chats', '$id'));

  File resolve(String relativePath) {
    final full = p.normalize(p.join(root.path, relativePath));
    if (!p.isWithin(root.path, full)) {
      throw ArgumentError('Path escapes private storage');
    }
    return File(full);
  }

  Future<void> deleteConversation(int id) async {
    final dir = conversationDir(id);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> sweepOrphans(Set<int> validIds) async {
    final chats = Directory(p.join(root.path, 'chats'));
    if (!await chats.exists()) return;
    await for (final entity in chats.list(followLinks: false)) {
      final id = int.tryParse(p.basename(entity.path));
      if (id == null || !validIds.contains(id)) {
        await entity.delete(recursive: true);
      }
    }
  }
}
