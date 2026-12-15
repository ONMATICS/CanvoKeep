import '../../../data/db/enums.dart';
import '../domain/chat_parser.dart';
import '../domain/import_models.dart';

class ImportMediaReference {
  const ImportMediaReference({
    required this.relativePath,
    required this.sizeBytes,
  });

  final String relativePath;
  final int sizeBytes;
}

const _deletedBodies = {'you deleted this message', 'this message was deleted'};

ImportRow importRowFromParsed(
  ParsedMessage message,
  ImportMediaReference? Function(String filename) findMedia,
) {
  var kind = MessageKind.text;
  ImportMedia? media;

  if (message.isSystem) {
    kind = MessageKind.system;
  } else if (message.attachmentName != null) {
    final name = message.attachmentName!;
    final found = findMedia(name);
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
  } else if (message.mediaOmitted) {
    kind = MessageKind.media;
    media = const ImportMedia(
      originalFilename: '',
      kind: MediaKind.other,
      availability: Availability.omitted,
    );
  } else if (_deletedBodies.contains(message.body.trim().toLowerCase())) {
    kind = MessageKind.deleted;
  }

  return ImportRow(
    seq: message.seq,
    sentAt: message.sentAt,
    kind: kind,
    body: message.body,
    sender: message.sender,
    media: media,
  );
}
