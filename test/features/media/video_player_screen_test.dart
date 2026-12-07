import 'dart:io';

import 'package:chat_archive/features/media/application/external_file_opener.dart';
import 'package:chat_archive/features/media/application/media_providers.dart';
import 'package:chat_archive/features/media/presentation/video_player_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/media_fakes.dart';

void main() {
  final file = File('/tmp/clip.mp4');

  Widget host(FakeVideoPlayback playback, FakeExternalOpener opener) {
    return ProviderScope(
      overrides: [
        videoPlaybackFactoryProvider.overrideWithValue((_) => playback),
        externalFileOpenerProvider.overrideWithValue(opener),
      ],
      child: MaterialApp(
        home: VideoPlayerScreen(file: file, title: 'clip.mp4'),
      ),
    );
  }

  testWidgets('initializes, starts playing and shows the duration', (
    tester,
  ) async {
    final playback = FakeVideoPlayback();
    await tester.pumpWidget(host(playback, FakeExternalOpener()));
    // The fake initializes synchronously during the first pump.
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pump();
    await tester.pump();

    expect(playback.log, ['init', 'play']);
    expect(find.text('1:30'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
  });

  testWidgets('the play button toggles playback', (tester) async {
    final playback = FakeVideoPlayback();
    await tester.pumpWidget(host(playback, FakeExternalOpener()));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(videoPlayPauseKey));
    await tester.pump();
    expect(playback.log.last, 'pause');
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

    await tester.tap(find.byKey(videoPlayPauseKey));
    await tester.pump();
    expect(playback.log.last, 'play');
  });

  testWidgets('tapping the video hides and shows the controls', (tester) async {
    final playback = FakeVideoPlayback();
    await tester.pumpWidget(host(playback, FakeExternalOpener()));
    await tester.pump();
    await tester.pump();

    final centerButton = tester.getCenter(find.byKey(videoPlayPauseKey));
    final screenCenter = tester.getCenter(find.byType(VideoPlayerScreen));
    expect(centerButton.dx, closeTo(screenCenter.dx, 1));
    expect(centerButton.dy, closeTo(screenCenter.dy, 1));

    final tapOutsideCenterButton = Offset(
      screenCenter.dx - 100,
      screenCenter.dy + 70,
    );
    await tester.tapAt(tapOutsideCenterButton);
    await tester.pump();
    expect(find.byKey(videoPlayPauseKey), findsNothing);

    await tester.tapAt(tapOutsideCenterButton);
    await tester.pump();
    expect(find.byKey(videoPlayPauseKey), findsOneWidget);
  });

  testWidgets('playback controls hide after the brief overlay interval', (
    tester,
  ) async {
    final playback = FakeVideoPlayback();
    await tester.pumpWidget(host(playback, FakeExternalOpener()));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(videoPlayPauseKey), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(find.byKey(videoPlayPauseKey), findsNothing);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('an unsupported video shows an error and can open elsewhere', (
    tester,
  ) async {
    final playback = FakeVideoPlayback(failInit: true);
    final opener = FakeExternalOpener();
    await tester.pumpWidget(host(playback, opener));
    await tester.pump();
    await tester.pump();

    expect(find.text(videoErrorLabel), findsOneWidget);
    expect(find.byKey(videoPlayPauseKey), findsNothing);

    await tester.tap(find.text('Open in another app'));
    await tester.pump();

    expect(opener.opened, [file.path]);
  });

  testWidgets('a failed external open explains why', (tester) async {
    final playback = FakeVideoPlayback(failInit: true);
    await tester.pumpWidget(
      host(playback, FakeExternalOpener(OpenOutcome.noApp)),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Open in another app'));
    await tester.pump();

    expect(find.text(openOutcomeMessage(OpenOutcome.noApp)), findsOneWidget);
  });

  testWidgets('leaving the screen disposes the video controller', (
    tester,
  ) async {
    final playback = FakeVideoPlayback();
    await tester.pumpWidget(host(playback, FakeExternalOpener()));
    await tester.pump();
    await tester.pump();
    expect(playback.disposed, isFalse);

    await tester.pumpWidget(const SizedBox());

    expect(playback.disposed, isTrue);
  });

  testWidgets('pauses when the app goes to the background', (tester) async {
    final playback = FakeVideoPlayback();
    await tester.pumpWidget(host(playback, FakeExternalOpener()));
    await tester.pump();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(playback.log.last, 'pause');
  });
}
