import '../../gallery/domain/gallery_models.dart';

class ConversationStats {
  const ConversationStats({
    required this.mediaCounts,
    required this.missingMedia,
    required this.omittedMedia,
    required this.bookmarks,
  });

  final Map<GalleryCategory, int> mediaCounts;
  final int missingMedia;
  final int omittedMedia;
  final int bookmarks;

  int get availableMedia => mediaCounts.values.fold(0, (sum, n) => sum + n);
}

class StorageBreakdown {
  const StorageBreakdown({
    required this.attachments,
    required this.thumbnails,
    required this.other,
  });

  final int attachments;
  final int thumbnails;
  final int other;

  int get total => attachments + thumbnails + other;

  static const empty = StorageBreakdown(
    attachments: 0,
    thumbnails: 0,
    other: 0,
  );
}
