import 'dart:io';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/external_file_opener.dart';
import '../application/media_providers.dart';
import '../application/video_playback.dart';
import '../domain/duration_format.dart';

const videoErrorLabel = 'This video can’t be played.';
const videoPlayPauseKey = ValueKey<String>('video-play-pause');

class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({super.key, required this.file, required this.title});

  final File file;
  final String title;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen>
    with WidgetsBindingObserver {
  late final VideoPlayback _playback = ref.read(videoPlaybackFactoryProvider)(
    widget.file,
  );
  bool _failed = false;
  bool _showControls = true;
  double? _dragFraction;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _playback.initialize();
      if (!mounted) return;
      await _playback.play();
      _scheduleHide();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _playback.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _playback.dispose();
    super.dispose();
  }

  Future<void> _togglePlay(VideoPlaybackValue value) async {
    if (value.playing) {
      await _playback.pause();
    } else {
      if (value.completed) await _playback.seekTo(Duration.zero);
      await _playback.play();
    }
    _showControls = true;
    _scheduleHide();
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _showControls = false);
      }
    });
  }

  Future<void> _openExternally() async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(externalFileOpenerProvider)
        .open(widget.file);
    if (outcome != OpenOutcome.opened) {
      messenger.showSnackBar(
        SnackBar(content: Text(openOutcomeMessage(outcome))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showControls
          ? AppBar(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              title: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : null,
      body: _failed
          ? _ErrorBody(onOpenExternally: _openExternally)
          : ValueListenableBuilder<VideoPlaybackValue>(
              valueListenable: _playback.value,
              builder: (context, value, _) {
                if (value.error != null) {
                  return _ErrorBody(onOpenExternally: _openExternally);
                }
                if (!value.initialized) {
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  );
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: AspectRatio(
                        aspectRatio: value.aspectRatio,
                        child: _playback.buildSurface(),
                      ),
                    ),
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _showControls = !_showControls);
                          if (_showControls) _scheduleHide();
                        },
                        child: const SizedBox.expand(),
                      ),
                    ),
                    if (_showControls)
                      _Controls(
                        value: value,
                        dragFraction: _dragFraction,
                        onToggle: () => _togglePlay(value),
                        onDrag: (v) {
                          _hideTimer?.cancel();
                          setState(() => _dragFraction = v);
                        },
                        onSeek: (v) {
                          _playback.seekTo(
                            Duration(
                              milliseconds: (v * value.duration.inMilliseconds)
                                  .round(),
                            ),
                          );
                          setState(() => _dragFraction = null);
                          _scheduleHide();
                        },
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.value,
    required this.dragFraction,
    required this.onToggle,
    required this.onDrag,
    required this.onSeek,
  });

  final VideoPlaybackValue value;
  final double? dragFraction;
  final VoidCallback onToggle;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final total = value.duration.inMilliseconds;
    final fraction = total == 0
        ? 0.0
        : (value.position.inMilliseconds / total).clamp(0.0, 1.0);
    final shown = dragFraction ?? fraction;
    final shownPosition = dragFraction == null
        ? value.position
        : Duration(milliseconds: (dragFraction! * total).round());
    const style = TextStyle(color: Colors.white, fontSize: 12);

    return Stack(
      children: [
        Center(
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            child: IconButton(
              key: videoPlayPauseKey,
              color: Colors.white,
              iconSize: 38,
              tooltip: value.playing ? 'Pause' : 'Play',
              icon: Icon(
                value.playing
                    ? Icons.pause_rounded
                    : (value.completed
                          ? Icons.replay_rounded
                          : Icons.play_arrow_rounded),
              ),
              onPressed: onToggle,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: Colors.black54,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 16, 2),
                child: Row(
                  children: [
                    Text(formatDuration(shownPosition), style: style),
                    Expanded(
                      child: Slider(
                        value: shown,
                        onChanged: total > 0 ? onDrag : null,
                        onChangeEnd: total > 0 ? onSeek : null,
                      ),
                    ),
                    Text(formatDuration(value.duration), style: style),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.onOpenExternally});

  final VoidCallback onOpenExternally;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              color: Colors.white70,
              size: 48,
            ),
            const SizedBox(height: 12),
            const Text(
              videoErrorLabel,
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: onOpenExternally,
              child: const Text('Open in another app'),
            ),
          ],
        ),
      ),
    );
  }
}
