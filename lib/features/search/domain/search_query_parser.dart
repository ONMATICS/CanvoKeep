const _maxInputLength = 200;
const _maxTerms = 12;

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _wordRun = RegExp(r'[\p{L}\p{N}]+', unicode: true);

class ParsedSearch {
  const ParsedSearch({
    required this.ftsTerms,
    required this.literals,
    required this.highlightTerms,
  });

  final List<String> ftsTerms;
  final List<String> literals;
  final List<String> highlightTerms;

  bool get isEmpty => ftsTerms.isEmpty && literals.isEmpty;

  String? get ftsExpression => ftsTerms.isEmpty ? null : ftsTerms.join(' ');
}

class _Token {
  const _Token(this.text, this.quoted);

  final String text;
  final bool quoted;
}

ParsedSearch parseSearchText(String input) {
  final text = input.length > _maxInputLength ? input.substring(0, _maxInputLength) : input;
  final tokens = _tokenize(text).take(_maxTerms).toList();

  final fts = <String>[];
  final literals = <String>[];
  final highlights = <String>{};

  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (_wordChar.hasMatch(token.text)) {
      final isLast = i == tokens.length - 1;
      final escaped = token.text.replaceAll('"', '""');
      fts.add('"$escaped"${(!token.quoted && isLast) ? '*' : ''}');
      for (final run in _wordRun.allMatches(token.text)) {
        highlights.add(run.group(0)!);
      }
    } else {
      literals.add(token.text);
      highlights.add(token.text);
    }
  }

  return ParsedSearch(
    ftsTerms: fts,
    literals: literals,
    highlightTerms: highlights.toList(),
  );
}

List<_Token> _tokenize(String input) {
  final tokens = <_Token>[];
  final buffer = StringBuffer();
  var inQuote = false;

  void flush({required bool quoted}) {
    final value = buffer.toString().trim();
    buffer.clear();
    if (value.isNotEmpty) tokens.add(_Token(value, quoted));
  }

  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    if (char == '"') {
      flush(quoted: inQuote);
      inQuote = !inQuote;
    } else if (!inQuote && char.trim().isEmpty) {
      flush(quoted: false);
    } else {
      buffer.write(char);
    }
  }
  flush(quoted: false);
  return tokens;
}
