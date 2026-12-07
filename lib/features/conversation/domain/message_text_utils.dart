class TextSegment {
  const TextSegment(this.text, {this.url});

  final String text;
  final String? url;

  bool get isLink => url != null;
}

final _linkPattern = RegExp(r'(?:https?://|www\.)[^\s<>"]+', caseSensitive: false);
const _trailingPunctuation = '.,;:!?)]}\'"';

List<TextSegment> splitLinks(String text) {
  final segments = <TextSegment>[];
  var cursor = 0;

  for (final match in _linkPattern.allMatches(text)) {
    var end = match.end;
    while (end > match.start && _trailingPunctuation.contains(text[end - 1])) {
      end--;
    }
    final raw = text.substring(match.start, end);
    if (raw.length < 5) continue;

    if (match.start > cursor) {
      segments.add(TextSegment(text.substring(cursor, match.start)));
    }
    final url = raw.toLowerCase().startsWith('www.') ? 'https://$raw' : raw;
    segments.add(TextSegment(raw, url: url));
    cursor = end;
  }

  if (cursor < text.length) segments.add(TextSegment(text.substring(cursor)));
  return segments;
}

bool isRtlText(String text) {
  for (final rune in text.runes) {
    if (_isNeutral(rune)) continue;
    return _isRtlRune(rune);
  }
  return false;
}

bool _isNeutral(int r) =>
    r < 0x41 ||
    (r >= 0x5B && r <= 0x60) ||
    (r >= 0x7B && r <= 0xBF) ||
    (r >= 0x2000 && r <= 0x2BFF) ||
    r >= 0x1F000 ||
    (r >= 0xFE00 && r <= 0xFE0F);

bool _isRtlRune(int r) =>
    (r >= 0x0590 && r <= 0x08FF) ||
    (r >= 0xFB1D && r <= 0xFDFF) ||
    (r >= 0xFE70 && r <= 0xFEFF);
