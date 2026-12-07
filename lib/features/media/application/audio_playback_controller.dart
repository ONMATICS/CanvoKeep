import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_backend.dart';
import 'media_providers.dart';

enum AudioStatus { idle, loading, playing, paused, completed, error }

const audioSpeeds = [1.0, 1.5, 2.0];

class AudioTrack {
  const AudioTrack({required this.key, required this.path});

  final String key;
  final String path;
}

class AudioPlaybackState {
  const AudioPlaybackState({
    this.activeKey,
    this.status = AudioStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1.0,
    this.errorMessage,
  });

  final String? activeKey;
  final AudioStatus status;
  final Duration position;
  final Duration duration;
  final double speed;
  final String? errorMessage;

  bool isActive(String key) => activeKey == key && status != AudioStatus.idle;

  AudioPlaybackState copyWith({
    AudioStatus? status,
    Duration? position,
    Duration? duration,
    double? speed,
  }) {
    return AudioPlaybackState(
      activeKey: activeKey,
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      speed: speed ?? this.speed,
      errorMessage: errorMessage,
    );
  }
}

class AudioPlaybackController extends AutoDisposeNotifier<AudioPlaybackState> {
  AudioBackend? _backend;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  int _request = 0;
  bool _disposed = false;

  @override
  AudioPlaybackState build() {
    ref.onDispose(_release);
    return const AudioPlaybackState();
  }

  Future<void> toggle(AudioTrack track) async {
    final current = state;
    if (current.activeKey == track.key) {
      switch (current.status) {
        case AudioStatus.playing:
          await pause();
          return;
        case AudioStatus.paused:
          await _resume();
          return;
        case AudioStatus.completed:
          await _restart();
          return;
        case AudioStatus.loading:
          return;
        case AudioStatus.idle:
        case AudioStatus.error:
          break;
      }
    }
    await _start(track);
  }

  Future<void> pause() async {
    final backend = _backend;
    if (backend == null || state.status != AudioStatus.playing) return;
    state = state.copyWith(status: AudioStatus.paused);
    try {
      await backend.pause();
    } catch (_) {}
  }

  Future<void> seek(Duration position) async {
    final backend = _backend;
    final status = state.status;
    if (backend == null ||
        (status != AudioStatus.playing && status != AudioStatus.paused && status != AudioStatus.completed)) {
      return;
    }
    final max = state.duration;
    var target = position < Duration.zero ? Duration.zero : position;
    if (max > Duration.zero && target > max) target = max;
    state = state.copyWith(position: target);
    try {
      await backend.seek(target);
    } catch (_) {}
  }

  Future<void> cycleSpeed() async {
    final index = audioSpeeds.indexOf(state.speed);
    final next = audioSpeeds[(index + 1) % audioSpeeds.length];
    state = state.copyWith(speed: next);
    try {
      await _backend?.setRate(next);
    } catch (_) {}
  }

  Future<void> stop() async {
    _request++;
    final backend = _backend;
    final speed = state.speed;
    state = AudioPlaybackState(speed: speed);
    if (backend == null) return;
    try {
      await backend.stop();
    } catch (_) {}
  }

  Future<void> _start(AudioTrack track) async {
    final request = ++_request;
    final backend = _ensureBackend();
    state = AudioPlaybackState(
      activeKey: track.key,
      status: AudioStatus.loading,
      speed: state.speed,
    );

    try {
      await backend.stop();
      if (_stale(request)) return;
      await backend.open(track.path);
      if (_stale(request)) return;
      await backend.setRate(state.speed);
      if (_stale(request)) return;
      await backend.play();
      if (_stale(request)) return;
      if (state.status == AudioStatus.loading) {
        state = state.copyWith(status: AudioStatus.playing);
      }
    } catch (_) {
      if (!_stale(request)) _fail(track.key);
    }
  }

  Future<void> _resume() async {
    final backend = _backend;
    if (backend == null) return;
    state = state.copyWith(status: AudioStatus.playing);
    try {
      await backend.play();
    } catch (_) {
      _fail(state.activeKey);
    }
  }

  Future<void> _restart() async {
    final backend = _backend;
    if (backend == null) return;
    state = state.copyWith(status: AudioStatus.playing, position: Duration.zero);
    try {
      await backend.seek(Duration.zero);
      await backend.play();
    } catch (_) {
      _fail(state.activeKey);
    }
  }

  AudioBackend _ensureBackend() {
    final existing = _backend;
    if (existing != null) return existing;

    final backend = ref.read(audioBackendFactoryProvider)();
    _backend = backend;
    _subscriptions
      ..add(backend.positionStream.listen(_onPosition))
      ..add(backend.durationStream.listen(_onDuration))
      ..add(backend.playingStream.listen(_onPlaying))
      ..add(backend.completedStream.listen(_onCompleted))
      ..add(backend.errorStream.listen(_onError));
    return backend;
  }

  void _onPosition(Duration position) {
    if (_disposed) return;
    final status = state.status;
    if (status == AudioStatus.playing || status == AudioStatus.paused) {
      state = state.copyWith(position: position);
    }
  }

  void _onDuration(Duration duration) {
    if (_disposed || state.activeKey == null || state.status == AudioStatus.idle) return;
    state = state.copyWith(duration: duration);
  }

  void _onPlaying(bool playing) {
    if (_disposed || state.activeKey == null) return;
    final status = state.status;
    if (playing && (status == AudioStatus.loading || status == AudioStatus.paused)) {
      state = state.copyWith(status: AudioStatus.playing);
    } else if (!playing && status == AudioStatus.playing) {
      state = state.copyWith(status: AudioStatus.paused);
    }
  }

  void _onCompleted(bool completed) {
    if (_disposed || !completed) return;
    final status = state.status;
    if (status == AudioStatus.playing || status == AudioStatus.paused) {
      state = state.copyWith(status: AudioStatus.completed, position: Duration.zero);
    }
  }

  void _onError(String message) {
    if (_disposed || state.activeKey == null) return;
    _fail(state.activeKey);
  }

  void _fail(String? key) {
    if (_disposed || key == null) return;
    state = AudioPlaybackState(
      activeKey: key,
      status: AudioStatus.error,
      speed: state.speed,
      errorMessage: 'This audio can’t be played.',
    );
  }

  bool _stale(int request) => _disposed || request != _request;

  void _release() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    final backend = _backend;
    _backend = null;
    backend?.dispose();
  }
}
