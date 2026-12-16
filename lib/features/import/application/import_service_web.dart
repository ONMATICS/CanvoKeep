import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../data/db/enums.dart';
import '../../../data/repositories/import_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../data/import_row_mapper.dart';
import '../data/web_archive_processor.dart';
import '../domain/chat_parser.dart';
import '../domain/import_models.dart';

class CancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
  }
}

class ImportService {
  ImportService({required ImportRepository repository, required this._storage})
    : _repo = repository;

  final ImportRepository _repo;
  final PrivateStorage _storage;

  Future<void> recoverInterrupted() async {
    for (final id in await _repo.incompleteIds()) {
      await _repo.deleteConversation(id);
      await _storage.deleteConversation(id);
    }
    await _storage.sweepOrphans(await _repo.completeIds());
  }

  Future<ImportResult> importBytes(
    List<int> zipBytes, {
    required String originalName,
    void Function(ImportProgress progress)? onProgress,
    CancelToken? cancel,
  }) async {
    _throwIfCancelled(cancel);
    onProgress?.call(const ImportProgress(ImportPhase.hashing));
    final fingerprint = sha256.convert(zipBytes).toString();
    _throwIfCancelled(cancel);

    final existing = await _repo.findByFingerprint(fingerprint);
    if (existing != null) {
      if (existing.importStatus == ImportStatus.complete.index) {
        throw ImportException(
          ImportErrorCode.duplicate,
          'This archive has already been imported.',
          conversationId: existing.id,
        );
      }
      await _discard(existing.id);
    }

    final int id;
    try {
      id = await _repo.createImporting(
        originalName: originalName,
        fingerprint: fingerprint,
      );
    } catch (error) {
      if (_isStorageQuotaError(error)) {
        throw const ImportException(
          ImportErrorCode.storage,
          'Browser storage is full. Free space on this device and try again. '
          'Previously imported chats have not been removed.',
        );
      }
      rethrow;
    }

    try {
      onProgress?.call(const ImportProgress(ImportPhase.extracting, 0));
      final extracted = const WebArchiveProcessor().extract(zipBytes);
      _throwIfCancelled(cancel);

      final mediaReferences = await _storeMedia(id, extracted.media, cancel);
      _throwIfCancelled(cancel);

      onProgress?.call(const ImportProgress(ImportPhase.parsing, 0));
      final lines = const LineSplitter().convert(
        utf8.decode(extracted.chatBytes, allowMalformed: true),
      );
      final order = ChatParser.detectDateOrder(lines);
      final parser = ChatParser(dateOrder: order);
      final batch = <ImportRow>[];
      var messageCount = 0;
      var mediaCount = 0;
      var missingMediaCount = 0;
      DateTime? firstAt;
      DateTime? lastAt;

      await for (final message in parser.parseStream(
        Stream.fromIterable(lines),
      )) {
        _throwIfCancelled(cancel);
        final row = importRowFromParsed(
          message,
          (name) => mediaReferences[name.toLowerCase()],
        );
        final media = row.media;
        if (media != null) {
          mediaCount++;
          if (media.availability == Availability.missing) {
            missingMediaCount++;
          }
        }
        firstAt = (firstAt == null || row.sentAt.isBefore(firstAt))
            ? row.sentAt
            : firstAt;
        lastAt = (lastAt == null || row.sentAt.isAfter(lastAt))
            ? row.sentAt
            : lastAt;
        messageCount++;
        batch.add(row);
        if (batch.length >= 1000) {
          await _repo.insertBatch(id, batch);
          batch.clear();
          onProgress?.call(
            ImportProgress(
              ImportPhase.parsing,
              lines.isEmpty ? 1 : messageCount / lines.length,
            ),
          );
          await Future<void>.delayed(Duration.zero);
        }
      }

      if (batch.isNotEmpty) {
        await _repo.insertBatch(id, batch);
      }
      _throwIfCancelled(cancel);

      if (messageCount == 0) {
        throw const ImportException(
          ImportErrorCode.noMessages,
          'No messages were found in this chat file.',
        );
      }

      onProgress?.call(const ImportProgress(ImportPhase.finalizing));
      await _repo.markComplete(
        id,
        originalName: extracted.chatTitle ?? originalName,
        messageCount: messageCount,
        firstAt: firstAt,
        lastAt: lastAt,
      );

      return ImportResult(
        conversationId: id,
        messageCount: messageCount,
        mediaCount: mediaCount,
        missingMediaCount: missingMediaCount,
      );
    } on ImportException {
      await _discard(id);
      rethrow;
    } catch (error) {
      await _discard(id);
      if (_isStorageQuotaError(error)) {
        throw const ImportException(
          ImportErrorCode.storage,
          'Browser storage is full. Free space on this device and try again. '
          'Previously imported chats have not been removed.',
        );
      }
      throw const ImportException(
        ImportErrorCode.unknown,
        'The import failed unexpectedly.',
      );
    }
  }

  Future<Map<String, ImportMediaReference>> _storeMedia(
    int conversationId,
    Map<String, WebExtractedMedia> media,
    CancelToken? cancel,
  ) async {
    final references = <String, ImportMediaReference>{};
    final usedNames = <String>{};
    for (final entry in media.entries) {
      _throwIfCancelled(cancel);
      final safeName = WebArchiveProcessor.safeFileName(entry.key);
      final storedName = WebArchiveProcessor.uniqueMediaName(
        safeName,
        usedNames,
      );
      final relativePath = 'chats/$conversationId/media/$storedName';
      try {
        await _storage.write(relativePath, entry.value.bytes);
      } catch (error) {
        if (_isStorageQuotaError(error)) {
          throw const ImportException(
            ImportErrorCode.storage,
            'Browser storage is full. Free space on this device and try again. '
            'Previously imported chats have not been removed.',
          );
        }
        throw const ImportException(
          ImportErrorCode.storage,
          'Could not save attachment data in browser storage.',
        );
      }
      references[entry.key.toLowerCase()] = ImportMediaReference(
        relativePath: relativePath,
        sizeBytes: entry.value.bytes.length,
      );
    }
    return references;
  }

  Future<void> _discard(int conversationId) async {
    try {
      await _repo.deleteConversation(conversationId);
    } finally {
      await _storage.deleteConversation(conversationId);
    }
  }

  void _throwIfCancelled(CancelToken? cancel) {
    if (cancel?.isCancelled ?? false) {
      throw const ImportException(
        ImportErrorCode.cancelled,
        'Import cancelled.',
      );
    }
  }

  bool _isStorageQuotaError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('quotaexceedederror') ||
        message.contains('ns_error_dom_quota_reached') ||
        message.contains('database or disk is full') ||
        message.contains('sqlite_full');
  }
}
