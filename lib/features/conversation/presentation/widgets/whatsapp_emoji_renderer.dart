import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:flutter/services.dart';

const whatsappEmojiAssetDirectory = 'assets/whatsapp_emoji';
const whatsappEmojiMappingAsset =
    '$whatsappEmojiAssetDirectory/sequence_map.json';

/// A text run is either ordinary message text or one complete WhatsApp emoji.
class WhatsAppEmojiTextRun {
  const WhatsAppEmojiTextRun.text(this.text) : glyph = null;
  const WhatsAppEmojiTextRun.emoji(this.text, this.glyph);

  final String text;
  final String? glyph;

  bool get isEmoji => glyph != null;
  String? get assetPath =>
      glyph == null ? null : '$whatsappEmojiAssetDirectory/$glyph.png';
}

/// Cached sequence-to-bitmap index used by conversation message text.
class WhatsAppEmojiSequenceMap {
  WhatsAppEmojiSequenceMap._(this._root, this.sequenceCount);

  static Future<WhatsAppEmojiSequenceMap>? _loadFuture;

  final _EmojiTrieNode _root;
  final int sequenceCount;

  static Future<WhatsAppEmojiSequenceMap> load() =>
      _loadFuture ??= _loadFromBundle();

  static Future<WhatsAppEmojiSequenceMap> _loadFromBundle() async {
    // Decode the small bundled index directly. AssetBundle.loadString switches
    // to an isolate above 50 KB, which is unnecessary for this one-time map
    // parse and makes the renderer harder to exercise in widget tests.
    final data = await rootBundle.load(whatsappEmojiMappingAsset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final source = utf8.decode(bytes);
    return WhatsAppEmojiSequenceMap.fromJson(source);
  }

  /// Parses the compact `sequences` index generated from the supplied
  /// glyph-to-Unicode mapping. Keys are hexadecimal code points separated by
  /// hyphens; variation selectors are omitted from keys but never from text.
  factory WhatsAppEmojiSequenceMap.fromJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('WhatsApp emoji map must be a JSON object.');
    }
    final rawSequences = decoded['sequences'];
    if (rawSequences is! Map<String, dynamic>) {
      throw const FormatException(
        'WhatsApp emoji map has no sequences object.',
      );
    }

    final root = _EmojiTrieNode();
    var count = 0;
    for (final entry in rawSequences.entries) {
      if (entry.value is! String || (entry.value as String).isEmpty) {
        throw FormatException('Invalid glyph for emoji sequence ${entry.key}.');
      }
      final codePoints = entry.key.split('-').map((part) {
        final value = int.tryParse(part, radix: 16);
        if (value == null || value < 0 || value > 0x10FFFF) {
          throw FormatException('Invalid Unicode sequence key: ${entry.key}.');
        }
        return value;
      });
      final sequence = codePoints.toList(growable: false);
      if (sequence.isEmpty) {
        throw const FormatException('WhatsApp emoji sequence cannot be empty.');
      }

      var node = root;
      for (final codePoint in sequence) {
        node = node.children.putIfAbsent(codePoint, _EmojiTrieNode.new);
      }
      if (node.glyph != null) {
        throw FormatException(
          'Duplicate WhatsApp emoji sequence: ${entry.key}.',
        );
      }
      node.glyph = entry.value as String;
      count++;
    }
    return WhatsAppEmojiSequenceMap._(root, count);
  }

  /// Longest trie match for a complete grapheme cluster. A partial match is
  /// rejected so an unsupported ZWJ or modifier sequence stays ordinary text.
  String? glyphForGrapheme(String grapheme) {
    final codePoints = [
      for (final rune in grapheme.runes)
        if (rune != 0xFE0E && rune != 0xFE0F) rune,
    ];
    if (codePoints.isEmpty) return null;

    var node = _root;
    String? longestGlyph;
    var longestLength = 0;
    for (var index = 0; index < codePoints.length; index++) {
      final next = node.children[codePoints[index]];
      if (next == null) break;
      node = next;
      if (node.glyph != null) {
        longestGlyph = node.glyph;
        longestLength = index + 1;
      }
    }
    return longestLength == codePoints.length ? longestGlyph : null;
  }

  List<WhatsAppEmojiTextRun> tokenize(String text) {
    final runs = <WhatsAppEmojiTextRun>[];
    final plainText = <String>[];

    void flushPlainText() {
      if (plainText.isEmpty) return;
      runs.add(WhatsAppEmojiTextRun.text(plainText.join()));
      plainText.clear();
    }

    for (final grapheme in text.characters) {
      final glyph = glyphForGrapheme(grapheme);
      if (glyph == null) {
        plainText.add(grapheme);
      } else {
        flushPlainText();
        runs.add(WhatsAppEmojiTextRun.emoji(grapheme, glyph));
      }
    }
    flushPlainText();
    return List.unmodifiable(runs);
  }
}

/// Whether [text] contains exactly one emoji grapheme and no other text.
///
/// This is used by the bubble layout before the asynchronous asset mapping is
/// loaded, so it recognizes the Unicode emoji sequence structure directly.
bool isSingleEmojiMessage(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.characters.length != 1) return false;

  final codePoints = trimmed.runes.toList(growable: false);
  if (codePoints.contains(0x20E3)) {
    return codePoints.every(
      (codePoint) =>
          (codePoint >= 0x30 && codePoint <= 0x39) ||
          codePoint == 0x23 ||
          codePoint == 0x2A ||
          codePoint == 0xFE0F ||
          codePoint == 0x20E3,
    );
  }
  var hasEmojiBase = false;
  for (final codePoint in codePoints) {
    if (codePoint == 0x200D ||
        codePoint == 0xFE0E ||
        codePoint == 0xFE0F ||
        (codePoint >= 0x1F3FB && codePoint <= 0x1F3FF) ||
        (codePoint >= 0xE0020 && codePoint <= 0xE007F)) {
      continue;
    }
    if (!_isEmojiBase(codePoint)) return false;
    hasEmojiBase = true;
  }
  return hasEmojiBase;
}

bool _isEmojiBase(int codePoint) {
  if (codePoint == 0x00A9 ||
      codePoint == 0x00AE ||
      codePoint == 0x203C ||
      codePoint == 0x2049 ||
      codePoint == 0x2122 ||
      codePoint == 0x2139 ||
      codePoint == 0x24C2 ||
      codePoint == 0x3030 ||
      codePoint == 0x303D ||
      codePoint == 0x3297 ||
      codePoint == 0x3299) {
    return true;
  }
  return (codePoint >= 0x2194 && codePoint <= 0x2199) ||
      (codePoint >= 0x21A9 && codePoint <= 0x21AA) ||
      (codePoint >= 0x2300 && codePoint <= 0x23FF) ||
      (codePoint >= 0x25AA && codePoint <= 0x25FE) ||
      (codePoint >= 0x2600 && codePoint <= 0x27BF) ||
      (codePoint >= 0x2934 && codePoint <= 0x2935) ||
      (codePoint >= 0x2B00 && codePoint <= 0x2BFF) ||
      (codePoint >= 0x1F000 && codePoint <= 0x1FAFF);
}

class _EmojiTrieNode {
  final Map<int, _EmojiTrieNode> children = {};
  String? glyph;
}
