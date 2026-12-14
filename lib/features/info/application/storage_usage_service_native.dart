import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../data/storage/private_storage.dart';
import '../domain/conversation_stats.dart';

class StorageUsageService {
  StorageUsageService(this._storage);

  final PrivateStorage _storage;

  Future<StorageBreakdown> breakdown(int conversationId) async {
    final root = _storage.conversationDir(conversationId);
    if (!await root.exists()) return StorageBreakdown.empty;

    var attachments = 0;
    var thumbnails = 0;
    var other = 0;

    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final length = await entity.length();
      final top = p.split(p.relative(entity.path, from: root.path)).first;
      switch (top) {
        case 'media':
          attachments += length;
        case 'thumbs':
          thumbnails += length;
        default:
          other += length;
      }
    }
    return StorageBreakdown(
      attachments: attachments,
      thumbnails: thumbnails,
      other: other,
    );
  }
}
