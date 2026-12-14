import '../../../data/repositories/message_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../domain/chat_message.dart';

enum ThumbnailStatus { ready, missing, invalid, failed }

class ThumbnailResult {
  const ThumbnailResult(this.status);

  final ThumbnailStatus status;
}

class ThumbnailService {
  ThumbnailService({
    required PrivateStorage storage,
    required MessageRepository messages,
    int targetWidth = 480,
    int maxConcurrent = 2,
    int maxSourceBytes = 64 * 1024 * 1024,
  });

  Future<ThumbnailResult> ensure(
    int conversationId,
    ChatAttachment attachment,
  ) async => const ThumbnailResult(ThumbnailStatus.failed);
}
