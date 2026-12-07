import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../../../data/db/enums.dart';
import '../domain/chat_parser.dart';
import '../domain/import_models.dart';
import 'archive_extractor.dart';

sealed class WorkerEvent {
  const WorkerEvent();
}

class WorkerReady extends WorkerEvent {
  const WorkerReady(this.ackPort, this.controlPort);
  final SendPort ackPort;
  final SendPort controlPort;
}

class WorkerProgress extends WorkerEvent {
  const WorkerProgress(this.phase, this.fraction);
  final ImportPhase phase;
  final double? fraction;
}

class WorkerBatch extends WorkerEvent {
  const WorkerBatch(this.rows);
  final List<ImportRow> rows;
}

class WorkerDone extends WorkerEvent {
  const WorkerDone({
    required this.chatTitle,
    required this.messageCount,
    required this.mediaCount,
    required this.missingMediaCount,
    required this.firstAt,
    required this.lastAt,
  });

  final String chatTitle;
  final int messageCount;
  final int mediaCount;
  final int missingMediaCount;
  final DateTime? firstAt;
  final DateTime? lastAt;
}

class WorkerFailure extends WorkerEvent {
  const WorkerFailure(this.code, this.message);
  final ImportErrorCode code;
  final String message;
}

class WorkerArgs {
  const WorkerArgs({
    required this.sendPort,
    required this.zipPath,
    required this.destDir,
    required this.relativeDir,
    required this.fallbackTitle,
    this.batchSize = 1000,
  });

  final SendPort sendPort;
  final String zipPath;
  final String destDir;
  final String relativeDir;
  final String fallbackTitle;
  final int batchSize;
}

const _maxInFlightBatches = 3;
const _deletedBodies = {'you deleted this message', 'this message was deleted'};
const importWorkerCancelSignal = 'cancelled';

Future<void> importWorkerMain(WorkerArgs args) async {
  final send = args.sendPort;
  final ack = ReceivePort();
  final control = ReceivePort();
  var inFlight = 0;
  var cancelled = false;
  Completer<void>? waiter;
  control.listen((message) {
    if (message == importWorkerCancelSignal) {
      cancelled = true;
      if (waiter != null && !waiter!.isCompleted) {
        waiter!.complete();
        waiter = null;
      }
    }
  });
  ack.listen((_) {
    inFlight--;
    if (waiter != null && inFlight < _maxInFlightBatches) {
      waiter!.complete();
      waiter = null;
    }
  });
  send.send(WorkerReady(ack.sendPort, control.sendPort));

  void throwIfCancelled() {
    if (cancelled) {
      throw const ImportException(
        ImportErrorCode.cancelled,
        'Import cancelled.',
      );
    }
  }

  try {
    throwIfCancelled();
    final extracted = await const ArchiveExtractor().extract(
      zipPath: args.zipPath,
      destDir: args.destDir,
      relativeDir: args.relativeDir,
      isCancelled: () => cancelled,
      onProgress: (f) => send.send(WorkerProgress(ImportPhase.extracting, f)),
    );
    throwIfCancelled();

    final chatFile = File(extracted.chatFilePath);
    final totalBytes = await chatFile.length();

    final order = await ChatParser.detectDateOrderFromStream(
      _lines(chatFile).takeWhile((_) => !cancelled),
    );
    throwIfCancelled();
    final parser = ChatParser(dateOrder: order);

    var bytesRead = 0;
    var lastReported = -1.0;
    final batch = <ImportRow>[];
    var total = 0;
    var mediaCount = 0;
    var missing = 0;
    DateTime? first;
    DateTime? last;

    Future<void> flush() async {
      if (batch.isEmpty) return;
      send.send(WorkerBatch(List.of(batch)));
      batch.clear();
      inFlight++;
      if (inFlight >= _maxInFlightBatches) {
        waiter = Completer<void>();
        await waiter!.future;
        throwIfCancelled();
      }
    }

    final lines = _lines(chatFile, onBytes: (n) => bytesRead += n);
    await for (final message in parser.parseStream(lines)) {
      throwIfCancelled();
      final row = _toRow(message, extracted.media);
      final media = row.media;
      if (media != null) {
        mediaCount++;
        if (media.availability == Availability.missing) missing++;
      }
      first = (first == null || row.sentAt.isBefore(first))
          ? row.sentAt
          : first;
      last = (last == null || row.sentAt.isAfter(last)) ? row.sentAt : last;
      total++;
      batch.add(row);
      if (batch.length >= args.batchSize) {
        await flush();
        final fraction = totalBytes == 0 ? 1.0 : bytesRead / totalBytes;
        if (fraction - lastReported >= 0.01) {
          lastReported = fraction;
          send.send(WorkerProgress(ImportPhase.parsing, fraction));
        }
      }
    }
    await flush();
    throwIfCancelled();

    if (total == 0) {
      throw const ImportException(
        ImportErrorCode.noMessages,
        'No messages were found in this chat file.',
      );
    }
    await chatFile.delete();

    send.send(
      WorkerDone(
        chatTitle: extracted.chatTitle ?? args.fallbackTitle,
        messageCount: total,
        mediaCount: mediaCount,
        missingMediaCount: missing,
        firstAt: first,
        lastAt: last,
      ),
    );
  } on ImportException catch (e) {
    send.send(WorkerFailure(e.code, e.message));
  } on FileSystemException {
    send.send(
      const WorkerFailure(
        ImportErrorCode.storage,
        'Could not access app storage.',
      ),
    );
  } catch (_) {
    send.send(
      const WorkerFailure(
        ImportErrorCode.unknown,
        'Import failed unexpectedly.',
      ),
    );
  } finally {
    ack.close();
    control.close();
  }
}

Stream<String> _lines(File file, {void Function(int bytes)? onBytes}) {
  Stream<List<int>> raw = file.openRead();
  if (onBytes != null) {
    raw = raw.map((chunk) {
      onBytes(chunk.length);
      return chunk;
    });
  }
  return raw
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());
}

ImportRow _toRow(ParsedMessage m, Map<String, ExtractedMedia> files) {
  var kind = MessageKind.text;
  ImportMedia? media;

  if (m.isSystem) {
    kind = MessageKind.system;
  } else if (m.attachmentName != null) {
    final name = m.attachmentName!;
    final found = files[name.toLowerCase()];
    kind = MessageKind.media;
    media = ImportMedia(
      originalFilename: name,
      kind: MediaKind.fromFilename(name),
      availability: found != null
          ? Availability.available
          : Availability.missing,
      relativePath: found?.relativePath,
      sizeBytes: found?.sizeBytes,
    );
  } else if (m.mediaOmitted) {
    kind = MessageKind.media;
    media = const ImportMedia(
      originalFilename: '',
      kind: MediaKind.other,
      availability: Availability.omitted,
    );
  } else if (_deletedBodies.contains(m.body.trim().toLowerCase())) {
    kind = MessageKind.deleted;
  }

  return ImportRow(
    seq: m.seq,
    sentAt: m.sentAt,
    kind: kind,
    body: m.body,
    sender: m.sender,
    media: media,
  );
}
