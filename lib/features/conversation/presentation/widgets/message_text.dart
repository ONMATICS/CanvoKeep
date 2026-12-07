import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/message_text_utils.dart';
import 'whatsapp_emoji_renderer.dart';

const _collapsedLength = 2500;

class MessageText extends StatefulWidget {
  const MessageText({
    super.key,
    required this.text,
    required this.style,
    required this.linkColor,
    required this.onOpenLink,
    this.trailing,
    this.emojiMap,
  });

  final String text;
  final TextStyle? style;
  final Color linkColor;
  final ValueChanged<String> onOpenLink;
  final double? trailing;
  final WhatsAppEmojiSequenceMap? emojiMap;

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _Piece {
  _Piece(this.runs, this.url, this.recognizer);

  final List<WhatsAppEmojiTextRun> runs;
  final String? url;
  final TapGestureRecognizer? recognizer;
}

class _MessageTextState extends State<MessageText> {
  final List<TapGestureRecognizer> _recognizers = [];
  List<_Piece> _pieces = const [];
  WhatsAppEmojiSequenceMap? _emojiMap;
  TapGestureRecognizer? _readMore;
  bool _expanded = false;
  late bool _rtl;

  bool get _truncated => !_expanded && widget.text.length > _collapsedLength;

  @override
  void initState() {
    super.initState();
    _rtl = isRtlText(widget.text);
    _emojiMap = widget.emojiMap;
    _parse();
    if (_emojiMap == null) _loadEmojiMap();
  }

  Future<void> _loadEmojiMap() async {
    try {
      final map = await WhatsAppEmojiSequenceMap.load();
      if (!mounted) return;
      setState(() {
        _emojiMap = map;
        _parse();
      });
    } catch (error) {
      // The text remains readable if the bundled mapping is unavailable.
      debugPrint('Could not load bundled WhatsApp emoji mapping: $error');
    }
  }

  @override
  void didUpdateWidget(MessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emojiMap != widget.emojiMap) {
      _emojiMap = widget.emojiMap;
      if (_emojiMap == null) _loadEmojiMap();
      _parse();
    }
    if (oldWidget.text != widget.text) {
      _rtl = isRtlText(widget.text);
      _expanded = false;
      _parse();
    }
  }

  void _parse() {
    _disposeRecognizers();
    final visible = _truncated
        ? _truncateAtGraphemeBoundary(widget.text)
        : widget.text;
    _pieces = [
      for (final segment in splitLinks(visible))
        _Piece(
          _emojiMap?.tokenize(segment.text) ??
              [WhatsAppEmojiTextRun.text(segment.text)],
          segment.url,
          _recognizerFor(segment.url),
        ),
    ];
    if (_truncated) {
      _readMore = TapGestureRecognizer()
        ..onTap = () => setState(() {
          _expanded = true;
          _parse();
        });
      _recognizers.add(_readMore!);
    }
  }

  String _truncateAtGraphemeBoundary(String text) {
    final result = StringBuffer();
    var length = 0;
    for (final grapheme in text.characters) {
      if (length + grapheme.length > _collapsedLength) break;
      result.write(grapheme);
      length += grapheme.length;
    }
    return result.toString();
  }

  TapGestureRecognizer? _recognizerFor(String? url) {
    if (url == null) return null;
    final recognizer = TapGestureRecognizer()
      ..onTap = () => widget.onOpenLink(url);
    _recognizers.add(recognizer);
    return recognizer;
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    _readMore = null;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final linkStyle = widget.style?.copyWith(
      color: widget.linkColor,
      decoration: TextDecoration.underline,
      decorationColor: widget.linkColor,
    );

    final fontSize =
        widget.style?.fontSize ??
        Theme.of(context).textTheme.bodyMedium?.fontSize ??
        14;
    final allRuns = [for (final piece in _pieces) ...piece.runs];
    final emojiCount = allRuns.where((run) => run.isEmoji).length;
    final hasVisibleText = allRuns.any(
      (run) => !run.isEmoji && run.text.trim().isNotEmpty,
    );
    final emojiScale = !hasVisibleText && emojiCount > 0
        ? switch (emojiCount) {
            1 => 2.8,
            2 => 2.1,
            3 => 1.7,
            _ => 1.45,
          }
        : 1.45;
    final emojiSize = fontSize * emojiScale;
    final pixelSize = (emojiSize * MediaQuery.of(context).devicePixelRatio)
        .ceil();
    final spans = <InlineSpan>[];
    for (final piece in _pieces) {
      for (final run in piece.runs) {
        final glyph = run.glyph;
        if (glyph == null) {
          spans.add(
            TextSpan(
              text: run.text,
              style: piece.recognizer == null ? null : linkStyle,
              recognizer: piece.recognizer,
            ),
          );
          continue;
        }

        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: piece.url == null
                  ? null
                  : () => widget.onOpenLink(piece.url!),
              child: Image(
                image: ResizeImage.resizeIfNeeded(
                  pixelSize,
                  pixelSize,
                  ExactAssetImage(run.assetPath!, scale: 1),
                ),
                width: emojiSize,
                height: emojiSize,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                semanticLabel: run.text,
              ),
            ),
          ),
        );
      }
    }

    final readMore = _readMore;
    if (readMore != null) {
      spans.add(
        TextSpan(text: '… Read more', style: linkStyle, recognizer: readMore),
      );
    }

    final trailing = widget.trailing;
    if (trailing != null) {
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: SizedBox(width: trailing, height: 14),
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans, style: widget.style),
      style: widget.style,
      textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr,
    );
  }
}
