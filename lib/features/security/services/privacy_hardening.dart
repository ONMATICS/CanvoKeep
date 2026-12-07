import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'privacy_platform.dart';

/// Removes leftovers of ZIP imports from the OS temp/cache directory.
///
/// Only entries whose names start with one of [prefixes] are deleted. Match
/// these to the temp names your import service and file picker use.
class TempFileCleaner {
  const TempFileCleaner({
    this.prefixes = const <String>[
      'onmatics_',
      'import_',
      'extract_',
      'file_picker',
    ],
  });

  final List<String> prefixes;

  /// Returns the number of top-level entries removed.
  Future<int> clean() async {
    var removed = 0;
    try {
      final tmp = await getTemporaryDirectory();
      if (!await tmp.exists()) return 0;
      await for (final entity in tmp.list(followLinks: false)) {
        final name = entity.path.split(Platform.pathSeparator).last;
        if (!prefixes.any(name.startsWith)) continue;
        try {
          await entity.delete(recursive: true);
          removed++;
        } on FileSystemException {
          // Still in use or already gone; the next launch retries.
        }
      }
    } on Object {
      // Cleanup is best effort and must never block startup.
    }
    return removed;
  }
}

class PrivacyHardening {
  const PrivacyHardening._();

  /// Call once at startup, after the lock controller is initialised.
  ///
  /// [privateEntities] should contain the directory (or file) that holds the
  /// Drift database and the directory that holds imported media/thumbnails.
  /// On iOS, excluding a directory excludes everything beneath it, including
  /// files created later.
  static Future<void> applyAtStartup({
    required PrivacyPlatform platform,
    required Iterable<FileSystemEntity> privateEntities,
    TempFileCleaner cleaner = const TempFileCleaner(),
  }) async {
    for (final entity in privateEntities) {
      if (entity is Directory && !await entity.exists()) {
        await entity.create(recursive: true);
      }
      await platform.excludeFromBackup(entity.path);
    }
    await cleaner.clean();
  }

  /// Deletes [target] only if it lives inside [root]. Use this from the
  /// conversation-deletion path so media and thumbnails cannot be removed or
  /// left behind through a wrong path. Also drops decoded images from memory.
  static Future<void> deleteWithin(
    Directory root,
    FileSystemEntity target,
  ) async {
    final rootPath = await root.resolveSymbolicLinks();
    if (await FileSystemEntity.type(target.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return;
    }
    final targetPath = await target.resolveSymbolicLinks();
    final prefix = rootPath.endsWith(Platform.pathSeparator)
        ? rootPath
        : '$rootPath${Platform.pathSeparator}';
    if (!targetPath.startsWith(prefix)) {
      throw const FileSystemException('Refusing to delete outside private root');
    }
    await target.delete(recursive: true);
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }
}
