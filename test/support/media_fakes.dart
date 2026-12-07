import 'dart:async';
import 'dart:io';

import 'package:chat_archive/features/media/application/audio_backend.dart';
import 'package:chat_archive/features/media/application/external_file_opener.dart';
import 'package:chat_archive/features/media/application/video_playback.dart';
import 'package:chat_archive/features/media/application/video_thumbnail_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class FakeAudioBackend implements AudioBackend {
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  final _completed = StreamController<bool>.broadcast();
  final _errors = StreamController<String>.broadcast();

  final List<String> log = [];
  bool disposed = false;
  Object? openError;
  Completer<void>? openGate;
  Duration mediaDuration = const Duration(seconds: 10);

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<Duration> get durationStream => _duration.stream;

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<bool> get completedStream => _completed.stream;

  @override
  Stream<String> get errorStream => _errors.stream;

  @override
  Future<void> open(String path) async {
    log.add('open:$path');
    final gate = openGate;
    if (gate != null) await gate.future;
    final error = openError;
    if (error != null) throw error;
    _duration.add(mediaDuration);
  }

  @override
  Future<void> play() async {
    log.add('play');
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    log.add('pause');
    _playing.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    log.add('seek:${position.inMilliseconds}');
    _position.add(position);
  }

  @override
  Future<void> setRate(double rate) async => log.add('rate:$rate');

  @override
  Future<void> stop() async {
    log.add('stop');
    _playing.add(false);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    log.add('dispose');
    await _position.close();
    await _duration.close();
    await _playing.close();
    await _completed.close();
    await _errors.close();
  }

  void emitPosition(Duration value) => _position.add(value);

  void emitCompleted() => _completed.add(true);

  void emitError(String message) => _errors.add(message);
}

class FakeVideoPlayback implements VideoPlayback {
  FakeVideoPlayback({this.failInit = false});

  final bool failInit;
  final ValueNotifier<VideoPlaybackValue> _value = ValueNotifier(const VideoPlaybackValue());
  final List<String> log = [];
  bool disposed = false;

  @override
  ValueListenable<VideoPlaybackValue> get value => _value;

  @override
  Future<void> initialize() async {
    log.add('init');
    if (failInit) throw StateError('unsupported');
    _value.value = const VideoPlaybackValue(initialized: true, duration: Duration(seconds: 90));
  }

  @override
  Future<void> play() async {
    log.add('play');
    _value.value = _value.value.copyWith(playing: true);
  }

  @override
  Future<void> pause() async {
    log.add('pause');
    _value.value = _value.value.copyWith(playing: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    log.add('seek:${position.inMilliseconds}');
    _value.value = _value.value.copyWith(position: position);
  }

  @override
  Widget buildSurface() => const SizedBox.expand();

  @override
  Future<void> dispose() async {
    disposed = true;
    log.add('dispose');
  }
}

class FakeExternalOpener implements ExternalFileOpener {
  FakeExternalOpener([this.outcome = OpenOutcome.opened]);

  final OpenOutcome outcome;
  final List<String> opened = [];

  @override
  Future<OpenOutcome> open(File file) async {
    opened.add(file.path);
    return outcome;
  }
}

class FakeFrameExtractor implements VideoFrameExtractor {
  FakeFrameExtractor({this.result = true, this.error});

  final bool result;
  final Object? error;
  int calls = 0;

  @override
  Future<bool> extract({
    required String sourcePath,
    required String destPath,
    required int width,
  }) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final failure = error;
    if (failure != null) throw failure;
    if (result) File(destPath).writeAsBytesSync([1, 2, 3]);
    return result;
  }
}
