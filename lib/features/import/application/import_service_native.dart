import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../../data/db/enums.dart';
import '../../../data/repositories/import_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../data/import_worker.dart';
import '../domain/import_models.dart';

class CancelToken {
  bool _cancelled = false;
  void Function()? _listener;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _listener?.call();
  }
}

Future<String> _hashInIsolate(String path) =>
    Isolate.run(() => _sha256Of(path));

Future<String> _sha256Of(String path) async {
  final digest = await sha256.bind(File(path).openRead()).first;
  return digest.toString();
}

class ImportService {
  ImportService({required ImportRepository repository, required this._storage})
    : _repo = repository;

  final ImportRepository _repo;
  final PrivateStorage _storage;

  Future<void> recoverInterrupted() async {
    for (final id in await _repo.incompleteIds()) {
      await _discard(id);
    }
    await _storage.sweepOrphans(await _repo.completeIds());
  }

  Future<ImportResult> importBytes(
    List<int> zipBytes, {
    required String originalName,
    void Function(ImportProgress progress)? onProgress,
    CancelToken? cancel,
  }) async {
    throw const ImportException(
      ImportErrorCode.unknown,
      'Byte-based ZIP import is not available on this platform.',
    );
  }

  Future<ImportResult> import(
    String zipPath, {
    void Function(ImportProgress progress)? onProgress,
    CancelToken? cancel,
  }) async {
    if (!await File(zipPath).exists()) {
      throw const ImportException(
        ImportErrorCode.fileNotFound,
        'The selected file could not be found.',
      );
    }
    _throwIfCancelled(cancel);

    onProgress?.call(const ImportProgress(ImportPhase.hashing));
    final fingerprint = await _hashInIsolate(zipPath);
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

    final fallbackTitle = p.basenameWithoutExtension(zipPath);
    final id = await _repo.createImporting(
      originalName: fallbackTitle,
      fingerprint: fingerprint,
    );

    try {
      return await _runWorker(id, zipPath, fallbackTitle, onProgress, cancel);
    } catch (_) {
      try {
        await _discard(id);
      } catch (_) {}
      rethrow;
    }
  }

  Future<ImportResult> _runWorker(
    int conversationId,
    String zipPath,
    String fallbackTitle,
    void Function(ImportProgress)? onProgress,
    CancelToken? cancel,
  ) async {
    _throwIfCancelled(cancel);
    final port = ReceivePort();
    final exitPort = ReceivePort();
    await Isolate.spawn(
      importWorkerMain,
      WorkerArgs(
        sendPort: port.sendPort,
        zipPath: zipPath,
        destDir: _storage.conversationDir(conversationId).path,
        relativeDir: _storage.relativeConversationDir(conversationId),
        fallbackTitle: fallbackTitle,
      ),
      onError: port.sendPort,
      onExit: exitPort.sendPort,
      errorsAreFatal: true,
    );

    SendPort? ack;
    SendPort? control;
    WorkerDone? done;
    cancel?._listener = () => control?.send(importWorkerCancelSignal);
    if (cancel?.isCancelled ?? false) cancel!._listener!.call();

    try {
      await for (final msg in port) {
        if (msg is WorkerReady) {
          ack = msg.ackPort;
          control = msg.controlPort;
          if (cancel?.isCancelled ?? false) {
            control.send(importWorkerCancelSignal);
          }
        } else if (msg is WorkerProgress) {
          onProgress?.call(ImportProgress(msg.phase, msg.fraction));
        } else if (msg is WorkerBatch) {
          await _repo.insertBatch(conversationId, msg.rows);
          ack?.send(null);
        } else if (msg is WorkerDone) {
          done = msg;
          break;
        } else if (msg is WorkerFailure) {
          throw ImportException(msg.code, msg.message);
        } else {
          throw const ImportException(
            ImportErrorCode.unknown,
            'Import stopped unexpectedly.',
          );
        }
      }
    } finally {
      cancel?._listener = null;
      control?.send(importWorkerCancelSignal);
      port.close();
      await exitPort.first;
      exitPort.close();
    }

    if (done == null) {
      throw const ImportException(
        ImportErrorCode.unknown,
        'Import stopped unexpectedly.',
      );
    }
    _throwIfCancelled(cancel);

    onProgress?.call(const ImportProgress(ImportPhase.finalizing));
    await _repo.markComplete(
      conversationId,
      originalName: done.chatTitle,
      messageCount: done.messageCount,
      firstAt: done.firstAt,
      lastAt: done.lastAt,
    );

    return ImportResult(
      conversationId: conversationId,
      messageCount: done.messageCount,
      mediaCount: done.mediaCount,
      missingMediaCount: done.missingMediaCount,
    );
  }

  Future<void> _discard(int conversationId) async {
    await _repo.deleteConversation(conversationId);
    await _storage.deleteConversation(conversationId);
  }

  void _throwIfCancelled(CancelToken? cancel) {
    if (cancel?.isCancelled ?? false) {
      throw const ImportException(
        ImportErrorCode.cancelled,
        'Import cancelled.',
      );
    }
  }
}
