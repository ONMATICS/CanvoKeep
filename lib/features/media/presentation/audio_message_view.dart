import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/chat_formatters.dart';
import '../../avatars/presentation/conversation_avatar.dart';
import '../../conversation/domain/chat_message.dart';
import '../../conversation/application/conversation_providers.dart';
import '../application/audio_playback_controller.dart';
import '../application/media_providers.dart';
import '../application/media_resolver.dart';
import '../domain/duration_format.dart';
import '../domain/media_formats.dart';
import 'media_info_tile.dart';

const mediaFileMissingLabel = 'File missing from storage';
const audioErrorLabel = 'This audio can’t be played.';
const voiceMessageLabel = 'Voice message';

typedef _AudioView = (AudioStatus, Duration, Duration, double);
const _AudioView _idleView = (AudioStatus.idle, Duration.zero, Duration.zero, 1.0);

class AudioMessageView extends ConsumerStatefulWidget {
  const AudioMessageView({super.key, required this.conversationId, required this.attachment});

  final int conversationId;
  final ChatAttachment attachment;

  @override
  ConsumerState<AudioMessageView> createState() => _AudioMessageViewState();
}

class _AudioMessageViewState extends ConsumerState<AudioMessageView> {
  late final MediaResolution _resolution = ref.read(mediaResolverProvider).resolve(
        widget.attachment,
        supportedExtensions: audioPlaybackExtensions,
      );
  late final String _key = '${widget.conversationId}:${widget.attachment.id}';
  double? _dragFraction;

  AudioPlaybackController get _controller => ref.read(audioPlaybackProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final resolution = _resolution;
    if (!resolution.isOk) {
      return MediaInfoTile(
        icon: Icons.error_outline,
        title: resolution.problem == MediaProblem.fileMissing
            ? mediaFileMissingLabel
            : mediaProblemMessage(resolution.problem!),
        subtitle: widget.attachment.originalFilename,
      );
    }

    final (status, position, duration, speed) = ref.watch(
      audioPlaybackProvider.select<_AudioView>((s) {
        if (!s.isActive(_key)) return _idleView;
        return (s.status, s.position, s.duration, s.speed);
      }),
    );

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final voice = isVoiceNote(widget.attachment.originalFilename);
    final active = status != AudioStatus.idle;
    final seekable = (status == AudioStatus.playing ||
            status == AudioStatus.paused ||
            status == AudioStatus.completed) &&
        duration > Duration.zero;
    final fraction = duration.inMilliseconds == 0
        ? 0.0
        : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    final shown = _dragFraction ?? fraction;
    final muted = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant, fontSize: 11);

    final String caption;
    if (status == AudioStatus.error) {
      caption = audioErrorLabel;
    } else if (active && duration > Duration.zero) {
      final current = _dragFraction == null
          ? position
          : Duration(milliseconds: (_dragFraction! * duration.inMilliseconds).round());
      caption = '${formatDuration(current)} / ${formatDuration(duration)}';
    } else if (voice) {
      caption = voiceMessageLabel;
    } else {
      caption = formatFileSize(widget.attachment.sizeBytes);
    }

    return SizedBox(
      width: mediaTileWidth,
      child: Row(
        children: [
          if (voice)
            ConversationAvatar(
              conversationId: widget.conversationId,
              name: ref.watch(conversationDetailsProvider(widget.conversationId)).valueOrNull?.title ?? 'Chat',
              radius: 20,
            ),
          if (voice) const SizedBox(width: 7),
          _PlayButton(
            status: status,
            onPressed: () => _controller.toggle(
              AudioTrack(key: _key, path: _resolution.file!.path),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!voice)
                  Text(
                    widget.attachment.originalFilename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                if (voice)
                  SizedBox(
                    height: 27,
                    child: _VoiceWaveform(
                      progress: shown,
                      color: scheme.primary,
                      inactiveColor: scheme.onSurface.withAlpha(55),
                      onChanged: (v) => setState(() => _dragFraction = v),
                      onChangeEnd: (v) {
                        if (seekable) _controller.seek(Duration(milliseconds: (v * duration.inMilliseconds).round()));
                        setState(() => _dragFraction = null);
                      },
                    ),
                  )
                else SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: SliderComponentShape.noOverlay,
                    activeTrackColor: scheme.primary,
                    inactiveTrackColor: scheme.onSurface.withAlpha(40),
                    thumbColor: scheme.primary,
                    disabledThumbColor: scheme.onSurface.withAlpha(70),
                    disabledActiveTrackColor: scheme.onSurface.withAlpha(70),
                    disabledInactiveTrackColor: scheme.onSurface.withAlpha(40),
                  ),
                  child: SizedBox(
                    height: 24,
                    child: Slider(
                      value: shown,
                      onChanged: seekable ? (v) => setState(() => _dragFraction = v) : null,
                      onChangeEnd: seekable
                          ? (v) {
                              _controller.seek(Duration(milliseconds: (v * duration.inMilliseconds).round()));
                              setState(() => _dragFraction = null);
                            }
                          : null,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(child: Text(caption, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    if (status == AudioStatus.playing || status == AudioStatus.paused)
                      _SpeedChip(speed: speed, onTap: _controller.cycleSpeed),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceWaveform extends StatelessWidget {
  const _VoiceWaveform({required this.progress, required this.color, required this.inactiveColor, required this.onChanged, required this.onChangeEnd});

  final double progress;
  final Color color;
  final Color inactiveColor;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  static const _heights = <double>[8, 13, 19, 11, 23, 15, 9, 18, 24, 12, 16, 8, 21, 14, 10, 20, 12, 24, 15, 9, 19, 13, 22, 10, 17, 8, 14, 20, 11, 18];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => onChangeEnd((d.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0)),
          onHorizontalDragUpdate: (d) => onChanged(((d.localPosition.dx) / constraints.maxWidth).clamp(0.0, 1.0)),
          onHorizontalDragEnd: (_) => onChangeEnd(progress),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [for (var i = 0; i < _heights.length; i++) Container(
              width: 2.5,
              height: _heights[i],
              decoration: BoxDecoration(color: i / _heights.length <= progress ? color : inactiveColor, borderRadius: BorderRadius.circular(3)),
            )],
          ),
        );
      });
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.status, required this.onPressed});

  final AudioStatus status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Widget icon;
    switch (status) {
      case AudioStatus.loading:
        icon = SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onPrimary),
        );
      case AudioStatus.playing:
        icon = Icon(Icons.pause_rounded, color: scheme.onPrimary);
      case AudioStatus.error:
        icon = Icon(Icons.refresh_rounded, color: scheme.onPrimary);
      case AudioStatus.idle:
      case AudioStatus.paused:
      case AudioStatus.completed:
        icon = Icon(Icons.play_arrow_rounded, color: scheme.onPrimary);
    }

    return Material(
      color: scheme.primary,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: status == AudioStatus.loading ? null : onPressed,
        child: SizedBox(width: 40, height: 40, child: Center(child: icon)),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({required this.speed, required this.onTap});

  final double speed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = speed == speed.roundToDouble() ? '${speed.toInt()}x' : '${speed}x';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: scheme.primary.withAlpha(30),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.primary),
        ),
      ),
    );
  }
}
