class HighlightSegment {
  const HighlightSegment(this.text, {this.match = false});

  final String text;
  final bool match;
}

List<HighlightSegment> buildExcerpt(
  String body,
  List<String> terms, {
  int maxLength = 160,
  int lead = 40,
}) {
  final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return const [];

  final cleaned = terms.where((t) => t.isNotEmpty).toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  var matches = <RegExpMatch>[];
  if (cleaned.isNotEmpty) {
    final pattern = RegExp(
      cleaned.map(RegExp.escape).join('|'),
      caseSensitive: false,
      unicode: true,
    );
    matches = pattern.allMatches(text).toList();
  }

  var start = 0;
  if (matches.isNotEmpty) {
    start = matches.first.start - lead;
    if (start < 0) start = 0;
    if (start > 0 && _isLowSurrogate(text.codeUnitAt(start))) start--;
  }
  var end = start + maxLength;
  if (end >= text.length) {
    end = text.length;
  } else if (_isLowSurrogate(text.codeUnitAt(end))) {
    end--;
  }

  final segments = <HighlightSegment>[];
  if (start > 0) segments.add(const HighlightSegment('…'));

  var cursor = start;
  for (final match in matches) {
    if (match.end <= start) continue;
    if (match.start >= end) break;
    final matchStart = match.start < start ? start : match.start;
    final matchEnd = match.end > end ? end : match.end;
    if (matchStart > cursor) segments.add(HighlightSegment(text.substring(cursor, matchStart)));
    segments.add(HighlightSegment(text.substring(matchStart, matchEnd), match: true));
    cursor = matchEnd;
  }
  if (cursor < end) segments.add(HighlightSegment(text.substring(cursor, end)));
  if (end < text.length) segments.add(const HighlightSegment('…'));
  return segments;
}

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;
