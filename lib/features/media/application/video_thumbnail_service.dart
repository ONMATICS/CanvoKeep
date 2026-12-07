import 'dart:async';
import 'dart:io';

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:path/path.dart' as p;

import '../../../data/repositories/message_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../../conversation/application/thumbnail_service.dart';
import '../../conversation/domain/chat_message.dart';

abstract class VideoFrameExtractor {
  Future<bool> extract({required String sourcePath, required String destPath, required int width});
}

class NativeVideoFrameExtractor implements VideoFrameExtractor {
  const NativeVideoFrameExtractor();

  @override
  Future<bool> extract({
    required String sourcePath,
    required String destPath,
    required int width,
  }) {
    return FcNativeVideoThumbnail().saveThumbnailToFile(
      srcFile: sourcePath,
      destFile: destPath,
      width: width,
      height: width,
      quality: 80,
    );
  }
}

class VideoThumbnailService {
  VideoThumbnailService({
    required PrivateStorage storage,
    required MessageRepository messages,
    required VideoFrameExtractor extractor,
    int width = 480,
  }) : this._(storage, messages, extractor, width);

  VideoThumbnailService._(this._storage, this._messages, this._extractor, this.width);

  final PrivateStorage _storage;
  final MessageRepository _messages;
  final VideoFrameExtractor _extractor;
  final int width;

  final Map<int, Future<ThumbnailResult>> _inFlight = {};
  final Set<int> _failed = {};
  Future<void> _queue = Future.value();

  Future<ThumbnailResult> ensure(int conversationId, ChatAttachment attachment) {
    if (_failed.contains(attachment.id)) {
      return Future.value(const ThumbnailResult(ThumbnailStatus.failed));
    }
    return _inFlight.putIfAbsent(
      attachment.id,
      () => _enqueue(() => _generate(conversationId, attachment))
          .whenComplete(() {
            _inFlight.remove(attachment.id);
          }),
    );
  }

  Future<T> _enqueue<T>(Future<T> Function() task) {
    final next = _queue.then((_) => task());
    _queue = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  Future<ThumbnailResult> _generate(int conversationId, ChatAttachment a) async {
    final relative = a.localPath;
    if (relative == null || relative.isEmpty) {
      return const ThumbnailResult(ThumbnailStatus.missing);
    }

    final String thumbRelative = p.posix.join(
      _storage.relativeConversationDir(conversationId),
      'thumbs',
      '${a.id}.jpg',
    );
    final File source;
    final File target;
    try {
      source = _storage.resolve(relative);
      target = _storage.resolve(thumbRelative);
    } on ArgumentError {
      return const ThumbnailResult(ThumbnailStatus.invalid);
    }

    if (!await source.exists()) return const ThumbnailResult(ThumbnailStatus.missing);
    if (await target.exists() && await target.length() > 0) {
      return ThumbnailResult(ThumbnailStatus.ready, target);
    }

    final partial = File('${target.path}.part.jpg');
    try {
      await target.parent.create(recursive: true);
      final created = await _extractor.extract(
        sourcePath: source.path,
        destPath: partial.path,
        width: width,
      );
      if (!created || !await partial.exists() || await partial.length() == 0) {
        _failed.add(a.id);
        return const ThumbnailResult(ThumbnailStatus.failed);
      }
      await partial.rename(target.path);
      await _messages.setThumbnailPath(a.id, thumbRelative);
      return ThumbnailResult(ThumbnailStatus.ready, target);
    } catch (_) {
      _failed.add(a.id);
      try {
        if (await partial.exists()) await partial.delete();
      } catch (_) {}
      return const ThumbnailResult(ThumbnailStatus.failed);
    }
  }
}
