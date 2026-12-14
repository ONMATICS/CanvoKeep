import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'blob_store.dart';

class PrivateStorage implements BlobStore {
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

  @override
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

  @override
  Future<void> write(String key, List<int> bytes) async {
    final file = resolve(key);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<List<int>?> read(String key) async {
    final file = resolve(key);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> delete(String key) async {
    final file = resolve(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<bool> exists(String key) => resolve(key).exists();

  @override
  Future<List<String>> list({int? conversationId}) async {
    final directory = conversationId == null
        ? root
        : conversationDir(conversationId);
    if (!await directory.exists()) return const [];
    final values = <String>[];
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) {
        values.add(
          p.relative(entity.path, from: root.path).replaceAll('\\', '/'),
        );
      }
    }
    return values;
  }

  @override
  Future<int> calculateUsage({int? conversationId}) async {
    var total = 0;
    for (final key in await list(conversationId: conversationId)) {
      final file = resolve(key);
      if (await file.exists()) total += await file.length();
    }
    return total;
  }

  @override
  Future<void> cleanupOrphans(Set<int> validConversationIds) =>
      sweepOrphans(validConversationIds);
}
