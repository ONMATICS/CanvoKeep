import 'package:flutter_riverpod/flutter_riverpod.dart';

class AudioPlaybackState {
  const AudioPlaybackState();
}

class WebAudioPlaybackController
    extends AutoDisposeNotifier<AudioPlaybackState> {
  @override
  AudioPlaybackState build() => const AudioPlaybackState();

  Future<void> pause() async {}
}

final audioPlaybackProvider =
    NotifierProvider.autoDispose<
      WebAudioPlaybackController,
      AudioPlaybackState
    >(WebAudioPlaybackController.new);
