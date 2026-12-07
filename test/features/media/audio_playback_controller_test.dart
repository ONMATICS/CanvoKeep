import 'dart:async';

import 'package:chat_archive/features/media/application/audio_playback_controller.dart';
import 'package:chat_archive/features/media/application/media_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/media_fakes.dart';

void main() {
  late FakeAudioBackend backend;
  late ProviderContainer container;
  late AudioPlaybackController controller;
  const trackA = AudioTrack(key: '1:1', path: '/a.opus');
  const trackB = AudioTrack(key: '1:2', path: '/b.mp3');

  AudioPlaybackState state() => container.read(audioPlaybackProvider);

  setUp(() {
    backend = FakeAudioBackend();
    container = ProviderContainer(overrides: [
      audioBackendFactoryProvider.overrideWithValue(() => backend),
    ]);
    container.listen(audioPlaybackProvider, (_, __) {});
    controller = container.read(audioPlaybackProvider.notifier);
  });

  tearDown(() => container.dispose());

  test('starts idle and creates no backend until used', () {
    expect(state().status, AudioStatus.idle);
    expect(state().activeKey, isNull);
    expect(backend.log, isEmpty);
  });

  test('toggle loads then plays the track', () async {
    final seen = <AudioStatus>[];
    container.listen(audioPlaybackProvider, (_, next) => seen.add(next.status));

    await controller.toggle(trackA);
    await pumpEventQueue();

    expect(seen.first, AudioStatus.loading);
    expect(state().status, AudioStatus.playing);
    expect(state().isActive(trackA.key), isTrue);
    expect(state().duration, const Duration(seconds: 10));
    expect(backend.log, ['stop', 'open:/a.opus', 'rate:1.0', 'play']);
  });

  test('toggle pauses and resumes the active track', () async {
    await controller.toggle(trackA);
    await controller.toggle(trackA);
    expect(state().status, AudioStatus.paused);

    await controller.toggle(trackA);
    await pumpEventQueue();

    expect(state().status, AudioStatus.playing);
    expect(backend.log.where((e) => e == 'pause'), hasLength(1));
    expect(backend.log.where((e) => e == 'play'), hasLength(2));
  });

  test('completion resets position and replays from the start', () async {
    await controller.toggle(trackA);
    backend.emitPosition(const Duration(seconds: 9));
    await pumpEventQueue();
    expect(state().position, const Duration(seconds: 9));

    backend.emitCompleted();
    await pumpEventQueue();
    expect(state().status, AudioStatus.completed);
    expect(state().position, Duration.zero);

    await controller.toggle(trackA);
    await pumpEventQueue();
    expect(state().status, AudioStatus.playing);
    expect(backend.log, containsAllInOrder(['seek:0', 'play']));
  });

  test('starting another message replaces the first', () async {
    await controller.toggle(trackA);
    await controller.toggle(trackB);
    await pumpEventQueue();

    expect(state().activeKey, trackB.key);
    expect(state().isActive(trackA.key), isFalse);
    expect(state().isActive(trackB.key), isTrue);
    expect(state().status, AudioStatus.playing);
    expect(backend.log.where((e) => e == 'stop'), hasLength(2));
    expect(backend.log, containsAllInOrder(['open:/a.opus', 'stop', 'open:/b.mp3']));
  });

  test('only the last of several rapid starts plays', () async {
    backend.openGate = null;
    await controller.toggle(trackA);
    backend.log.clear();

    final gate = backend.openGate = Completer<void>();
    final first = controller.toggle(trackB);
    await pumpEventQueue();
    final second = controller.toggle(const AudioTrack(key: '1:3', path: '/c.wav'));
    await pumpEventQueue();
    gate.complete();
    await Future.wait([first, second]);
    await pumpEventQueue();

    expect(state().activeKey, '1:3');
    expect(state().status, AudioStatus.playing);
    expect(backend.log.where((e) => e == 'play'), hasLength(1));
  });

  test('a failing open ends in an error that can be retried', () async {
    backend.openError = StateError('unsupported');

    await controller.toggle(trackA);

    expect(state().status, AudioStatus.error);
    expect(state().errorMessage, isNotNull);

    backend.openError = null;
    await controller.toggle(trackA);
    await pumpEventQueue();

    expect(state().status, AudioStatus.playing);
  });

  test('an engine error while playing is surfaced', () async {
    await controller.toggle(trackA);

    backend.emitError('decoder failed');
    await pumpEventQueue();

    expect(state().status, AudioStatus.error);
  });

  test('seek clamps to the duration and is ignored when nothing plays', () async {
    await controller.seek(const Duration(seconds: 3));
    expect(backend.log, isEmpty);

    await controller.toggle(trackA);
    await pumpEventQueue();
    await controller.seek(const Duration(seconds: 4));
    expect(state().position, const Duration(seconds: 4));
    expect(backend.log, contains('seek:4000'));

    await controller.seek(const Duration(seconds: 99));
    expect(state().position, const Duration(seconds: 10));
  });

  test('speed cycles through 1x, 1.5x and 2x and applies to new tracks', () async {
    await controller.toggle(trackA);
    await controller.cycleSpeed();
    expect(state().speed, 1.5);
    await controller.cycleSpeed();
    expect(state().speed, 2.0);

    await controller.toggle(trackB);

    expect(backend.log, containsAllInOrder(['rate:1.5', 'rate:2.0', 'open:/b.mp3', 'rate:2.0']));

    await controller.cycleSpeed();
    expect(state().speed, 1.0);
  });

  test('pause only affects playing audio', () async {
    await controller.pause();
    expect(backend.log, isEmpty);

    await controller.toggle(trackA);
    await controller.pause();

    expect(state().status, AudioStatus.paused);
  });

  test('stop returns to idle but keeps the chosen speed', () async {
    await controller.toggle(trackA);
    await controller.cycleSpeed();

    await controller.stop();

    expect(state().status, AudioStatus.idle);
    expect(state().activeKey, isNull);
    expect(state().speed, 1.5);
  });

  test('stop without a backend does nothing harmful', () async {
    await controller.stop();

    expect(backend.log, isEmpty);
    expect(state().status, AudioStatus.idle);
  });

  test('disposing the provider releases the backend', () async {
    await controller.toggle(trackA);
    expect(backend.disposed, isFalse);

    container.dispose();

    expect(backend.disposed, isTrue);
  });

  test('a start that finishes after disposal does not touch state', () async {
    final gate = backend.openGate = Completer<void>();
    final pending = controller.toggle(trackA);
    await pumpEventQueue();

    container.dispose();
    gate.complete();

    await expectLater(pending, completes);
    expect(backend.log.where((e) => e == 'play'), isEmpty);
  });
}
