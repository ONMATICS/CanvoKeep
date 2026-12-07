import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

class VideoPlaybackValue {
  const VideoPlaybackValue({
    this.initialized = false,
    this.playing = false,
    this.completed = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.aspectRatio = 16 / 9,
    this.error,
  });

  final bool initialized;
  final bool playing;
  final bool completed;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
  final String? error;

  VideoPlaybackValue copyWith({
    bool? initialized,
    bool? playing,
    bool? completed,
    Duration? position,
    Duration? duration,
    double? aspectRatio,
    String? error,
  }) {
    return VideoPlaybackValue(
      initialized: initialized ?? this.initialized,
      playing: playing ?? this.playing,
      completed: completed ?? this.completed,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      error: error ?? this.error,
    );
  }
}

abstract class VideoPlayback {
  ValueListenable<VideoPlaybackValue> get value;

  Future<void> initialize();

  Future<void> play();

  Future<void> pause();

  Future<void> seekTo(Duration position);

  Widget buildSurface();

  Future<void> dispose();
}

class VideoPlayerBackend implements VideoPlayback {
  VideoPlayerBackend(File file) : _controller = VideoPlayerController.file(file);

  final VideoPlayerController _controller;
  final ValueNotifier<VideoPlaybackValue> _value = ValueNotifier(const VideoPlaybackValue());
  bool _disposed = false;

  @override
  ValueListenable<VideoPlaybackValue> get value => _value;

  @override
  Future<void> initialize() async {
    await _controller.initialize();
    if (_disposed) return;
    _controller.addListener(_sync);
    _sync();
  }

  void _sync() {
    if (_disposed) return;
    final v = _controller.value;
    final atEnd = v.isInitialized && v.duration > Duration.zero && v.position >= v.duration;
    _value.value = VideoPlaybackValue(
      initialized: v.isInitialized,
      playing: v.isPlaying,
      completed: atEnd && !v.isPlaying,
      position: v.position,
      duration: v.duration,
      aspectRatio: v.aspectRatio > 0 ? v.aspectRatio : 16 / 9,
      error: v.hasError ? v.errorDescription : null,
    );
  }

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Widget buildSurface() => VideoPlayer(_controller);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_sync);
    await _controller.dispose();
    _value.dispose();
  }
}
