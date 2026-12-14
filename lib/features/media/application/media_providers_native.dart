import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../conversation/application/conversation_providers.dart';
import 'audio_backend.dart';
import 'audio_playback_controller.dart';
import 'external_file_opener.dart';
import 'media_resolver.dart';
import 'video_playback.dart';
import 'video_thumbnail_service.dart';

final mediaResolverProvider = Provider<MediaResolver>(
  (ref) => MediaResolver(ref.watch(privateStorageProvider)),
);

final audioBackendFactoryProvider = Provider<AudioBackend Function()>(
  (ref) => MediaKitAudioBackend.new,
);

final audioPlaybackProvider =
    NotifierProvider.autoDispose<AudioPlaybackController, AudioPlaybackState>(
      AudioPlaybackController.new,
    );

final videoPlaybackFactoryProvider = Provider<VideoPlayback Function(File)>(
  (ref) => VideoPlayerBackend.new,
);

final videoFrameExtractorProvider = Provider<VideoFrameExtractor>(
  (ref) => const NativeVideoFrameExtractor(),
);

final videoThumbnailServiceProvider = Provider<VideoThumbnailService>(
  (ref) => VideoThumbnailService(
    storage: ref.watch(privateStorageProvider),
    messages: ref.watch(messageRepositoryProvider),
    extractor: ref.watch(videoFrameExtractorProvider),
  ),
);

final externalFileOpenerProvider = Provider<ExternalFileOpener>(
  (ref) => const OpenFilexOpener(),
);
