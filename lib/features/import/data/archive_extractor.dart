import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../domain/import_models.dart';

class ExtractedMedia {
  const ExtractedMedia(this.relativePath, this.sizeBytes);

  final String relativePath;
  final int sizeBytes;
}

class ExtractedArchive {
  const ExtractedArchive({
    required this.chatTitle,
    required this.chatFilePath,
    required this.media,
  });

  final String? chatTitle;
  final String chatFilePath;
  final Map<String, ExtractedMedia> media;
}

class ArchiveExtractor {
  const ArchiveExtractor({
    this.maxEntries = 200000,
    this.maxTotalBytes = 16 * 1024 * 1024 * 1024,
  });

  final int maxEntries;
  final int maxTotalBytes;

  static final _titlePattern = RegExp(
    r'^WhatsApp Chat (?:with |- )?(.+)\.txt$',
    caseSensitive: false,
  );

  Future<ExtractedArchive> extract({
    required String zipPath,
    required String destDir,
    required String relativeDir,
    bool Function()? isCancelled,
    void Function(double fraction)? onProgress,
  }) async {
    void throwIfCancelled() {
      if (isCancelled?.call() ?? false) {
        throw const ImportException(
          ImportErrorCode.cancelled,
          'Import cancelled.',
        );
      }
    }

    throwIfCancelled();
    final input = InputFileStream(zipPath);
    try {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeStream(input, throwOnError: true);
      } catch (_) {
        throwIfCancelled();
        throw const ImportException(
          ImportErrorCode.corruptArchive,
          'The ZIP file is corrupt or unreadable.',
        );
      }
      throwIfCancelled();

      final entries = <ArchiveFile, String>{};
      var totalBytes = 0;
      var fileCount = 0;
      for (final file in archive.files) {
        throwIfCancelled();
        if (!file.isFile) continue;
        if (++fileCount > maxEntries) {
          throw const ImportException(
            ImportErrorCode.archiveTooLarge,
            'The archive has too many files.',
          );
        }
        final base = _safeBaseName(file.name);
        if (base == null) continue;
        totalBytes += file.size;
        if (totalBytes > maxTotalBytes) {
          throw const ImportException(
            ImportErrorCode.archiveTooLarge,
            'The archive is too large.',
          );
        }
        entries[file] = base;
      }

      final chatEntry = _pickChatFile(entries);
      if (chatEntry == null) {
        throw const ImportException(
          ImportErrorCode.noChatFile,
          'No WhatsApp chat text file found.',
        );
      }

      final mediaDir = Directory(p.join(destDir, 'media'));
      await mediaDir.create(recursive: true);
      final chatPath = p.join(destDir, 'chat.txt');

      final media = <String, ExtractedMedia>{};
      final usedNames = <String>{};
      var written = 0;

      try {
        for (final entry in entries.entries) {
          throwIfCancelled();
          final file = entry.key;
          final isChat = identical(file, chatEntry);
          final String target;
          String? storedName;
          if (isChat) {
            target = chatPath;
          } else {
            storedName = _uniqueName(_fsName(entry.value), usedNames);
            target = p.join(mediaDir.path, storedName);
          }
          if (!p.isWithin(destDir, target)) {
            throw const ImportException(
              ImportErrorCode.unsafePath,
              'Archive contains an unsafe path.',
            );
          }

          final out = OutputFileStream(target);
          try {
            file.writeContent(out);
          } finally {
            await out.close();
          }
          throwIfCancelled();

          if (!isChat) {
            media.putIfAbsent(
              entry.value.toLowerCase(),
              () => ExtractedMedia(
                p.posix.join(relativeDir, 'media', storedName!),
                file.size,
              ),
            );
          }
          written += file.size;
          if (totalBytes > 0) onProgress?.call(written / totalBytes);
        }
      } on ImportException {
        rethrow;
      } on FileSystemException {
        throw const ImportException(
          ImportErrorCode.storage,
          'Could not write to app storage.',
        );
      } catch (_) {
        throw const ImportException(
          ImportErrorCode.corruptArchive,
          'The ZIP file is corrupt or unreadable.',
        );
      }

      return ExtractedArchive(
        chatTitle: _titleFrom(entries[chatEntry]!),
        chatFilePath: chatPath,
        media: media,
      );
    } finally {
      await input.close();
    }
  }

  static String? _safeBaseName(String entryName) {
    final normalized = entryName.replaceAll('\\', '/');
    if (normalized.contains('\u0000') ||
        normalized.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      throw const ImportException(
        ImportErrorCode.unsafePath,
        'Archive contains an unsafe path.',
      );
    }
    final parts = normalized.split('/');
    if (parts.contains('..')) {
      throw const ImportException(
        ImportErrorCode.unsafePath,
        'Archive contains an unsafe path.',
      );
    }
    if (parts.first == '__MACOSX') return null;
    String? base;
    for (final part in parts) {
      if (part.isNotEmpty && part != '.') base = part;
    }
    if (base == null || base.startsWith('._')) return null;
    return base;
  }

  static ArchiveFile? _pickChatFile(Map<ArchiveFile, String> entries) {
    ArchiveFile? best;
    var bestScore = -1;
    var bestSize = -1;
    for (final entry in entries.entries) {
      final name = entry.value;
      if (!name.toLowerCase().endsWith('.txt')) continue;
      final score = name == '_chat.txt'
          ? 2
          : name.toLowerCase().startsWith('whatsapp chat')
          ? 1
          : 0;
      final size = entry.key.size;
      if (score > bestScore || (score == bestScore && size > bestSize)) {
        best = entry.key;
        bestScore = score;
        bestSize = size;
      }
    }
    return best;
  }

  static String? _titleFrom(String chatFileName) {
    final match = _titlePattern.firstMatch(chatFileName);
    final title = match?.group(1)?.trim();
    return (title == null || title.isEmpty) ? null : title;
  }

  static String _fsName(String base) {
    final cleaned = base.replaceAll(RegExp(r'[\u0000-\u001f]'), '_');
    if (utf8.encode(cleaned).length <= 200) return cleaned;
    final dot = cleaned.lastIndexOf('.');
    final ext = (dot > 0 && cleaned.length - dot <= 10)
        ? cleaned.substring(dot)
        : '';
    return '${sha256.convert(utf8.encode(cleaned)).toString().substring(0, 32)}$ext';
  }

  static String _uniqueName(String name, Set<String> used) {
    var candidate = name;
    var n = 1;
    while (!used.add(candidate.toLowerCase())) {
      final dot = name.lastIndexOf('.');
      candidate = dot > 0
          ? '${name.substring(0, dot)} ($n)${name.substring(dot)}'
          : '$name ($n)';
      n++;
    }
    return candidate;
  }
}
