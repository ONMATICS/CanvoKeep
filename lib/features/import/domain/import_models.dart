import '../../../data/db/enums.dart';

enum ImportPhase { hashing, extracting, parsing, finalizing }

class ImportProgress {
  const ImportProgress(this.phase, [this.fraction]);

  final ImportPhase phase;
  final double? fraction;
}

enum ImportErrorCode {
  fileNotFound,
  corruptArchive,
  unsafePath,
  noChatFile,
  noMessages,
  archiveTooLarge,
  duplicate,
  cancelled,
  storage,
  unknown,
}

class ImportException implements Exception {
  const ImportException(this.code, this.message, {this.conversationId});

  final ImportErrorCode code;
  final String message;
  final int? conversationId;

  @override
  String toString() => 'ImportException(${code.name}): $message';
}

class ImportMedia {
  const ImportMedia({
    required this.originalFilename,
    required this.kind,
    required this.availability,
    this.relativePath,
    this.sizeBytes,
  });

  final String originalFilename;
  final MediaKind kind;
  final Availability availability;
  final String? relativePath;
  final int? sizeBytes;
}

class ImportRow {
  const ImportRow({
    required this.seq,
    required this.sentAt,
    required this.kind,
    required this.body,
    this.sender,
    this.media,
  });

  final int seq;
  final DateTime sentAt;
  final MessageKind kind;
  final String body;
  final String? sender;
  final ImportMedia? media;
}

class ImportResult {
  const ImportResult({
    required this.conversationId,
    required this.messageCount,
    required this.mediaCount,
    required this.missingMediaCount,
  });

  final int conversationId;
  final int messageCount;
  final int mediaCount;
  final int missingMediaCount;
}
