import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../domain/import_models.dart';

class WebExtractedMedia {
  const WebExtractedMedia(this.bytes);

  final Uint8List bytes;
}

class WebExtractedArchive {
  const WebExtractedArchive({
    required this.chatTitle,
    required this.chatBytes,
    required this.media,
  });

  final String? chatTitle;
  final Uint8List chatBytes;
  final Map<String, WebExtractedMedia> media;
}

class WebArchiveProcessor {
  const WebArchiveProcessor({
    this.maxEntries = 200000,
    this.maxTotalBytes = 16 * 1024 * 1024 * 1024,
  });

  final int maxEntries;
  final int maxTotalBytes;

  static final _titlePattern = RegExp(
    r'^WhatsApp Chat (?:with |- )?(.+)\.txt$',
    caseSensitive: false,
  );

  WebExtractedArchive extract(List<int> bytes) {
    if (bytes.length < 22 ||
        bytes[0] != 0x50 ||
        bytes[1] != 0x4B ||
        (bytes[2] != 0x03 && bytes[2] != 0x05 && bytes[2] != 0x07) ||
        (bytes[3] != 0x04 && bytes[3] != 0x06 && bytes[3] != 0x08)) {
      throw const ImportException(
        ImportErrorCode.corruptArchive,
        'The selected file is not a valid ZIP archive.',
      );
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(
        bytes,
        verify: true,
        throwOnError: true,
      );
    } catch (_) {
      throw const ImportException(
        ImportErrorCode.corruptArchive,
        'The ZIP file is corrupt or unreadable.',
      );
    }

    final entries = <ArchiveFile, String>{};
    var totalBytes = 0;
    var fileCount = 0;
    for (final file in archive.files) {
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

    try {
      final media = <String, WebExtractedMedia>{};
      for (final entry in entries.entries) {
        final file = entry.key;
        if (identical(file, chatEntry)) continue;
        media.putIfAbsent(
          entry.value.toLowerCase(),
          () => WebExtractedMedia(file.content),
        );
      }

      return WebExtractedArchive(
        chatTitle: _titleFrom(entries[chatEntry]!),
        chatBytes: chatEntry.content,
        media: media,
      );
    } catch (_) {
      throw const ImportException(
        ImportErrorCode.corruptArchive,
        'The ZIP file is corrupt or unreadable.',
      );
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

  static String uniqueMediaName(String name, Set<String> used) {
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

  static String safeFileName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\u0000-\u001f]'), '_');
    if (utf8.encode(cleaned).length <= 200) return cleaned;
    final dot = cleaned.lastIndexOf('.');
    final ext = (dot > 0 && cleaned.length - dot <= 10)
        ? cleaned.substring(dot)
        : '';
    return '${sha256.convert(utf8.encode(cleaned)).toString().substring(0, 32)}$ext';
  }
}
