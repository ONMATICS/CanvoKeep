import '../../../data/db/enums.dart';
import '../../conversation/domain/chat_message.dart';

enum GalleryCategory {
  photos('Photos', [MediaKind.image]),
  videos('Videos', [MediaKind.video]),
  audio('Audio', [MediaKind.audio]),
  documents('Documents', [MediaKind.document]),
  other('Other', [MediaKind.contact, MediaKind.other]);

  const GalleryCategory(this.label, this.kinds);

  final String label;
  final List<MediaKind> kinds;

  static GalleryCategory of(MediaKind kind) {
    for (final category in values) {
      if (category.kinds.contains(kind)) return category;
    }
    return other;
  }

  static GalleryCategory? byName(String? name) {
    for (final category in values) {
      if (category.name == name) return category;
    }
    return null;
  }
}

class GalleryCursor {
  const GalleryCursor(this.seq, this.attachmentId);

  final int seq;
  final int attachmentId;
}

class GalleryItem {
  const GalleryItem({
    required this.attachmentId,
    required this.messageId,
    required this.conversationId,
    required this.seq,
    required this.filename,
    required this.kind,
    required this.sentAt,
    this.localPath,
    this.thumbnailPath,
    this.sizeBytes,
    this.sender,
  });

  final int attachmentId;
  final int messageId;
  final int conversationId;
  final int seq;
  final String filename;
  final MediaKind kind;
  final DateTime sentAt;
  final String? localPath;
  final String? thumbnailPath;
  final int? sizeBytes;
  final String? sender;

  ChatAttachment toAttachment() => ChatAttachment(
    id: attachmentId,
    originalFilename: filename,
    kind: kind,
    availability: Availability.available,
    localPath: localPath,
    thumbnailPath: thumbnailPath,
    sizeBytes: sizeBytes,
  );
}

class GalleryPage {
  const GalleryPage({required this.items, required this.hasMore, this.cursor});

  final List<GalleryItem> items;
  final bool hasMore;
  final GalleryCursor? cursor;
}
