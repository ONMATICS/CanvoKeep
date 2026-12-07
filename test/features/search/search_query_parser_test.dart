import 'package:chat_archive/features/search/domain/highlight.dart';
import 'package:chat_archive/features/search/domain/search_query_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseSearchText', () {
    test('quotes every word and makes the last one a prefix', () {
      final parsed = parseSearchText('hello world');

      expect(parsed.ftsTerms, ['"hello"', '"world"*']);
      expect(parsed.ftsExpression, '"hello" "world"*');
      expect(parsed.highlightTerms, ['hello', 'world']);
    });

    test('keeps quoted phrases together and exact', () {
      final parsed = parseSearchText('say "good morning" now');

      expect(parsed.ftsTerms, ['"say"', '"good morning"', '"now"*']);
      expect(parsed.highlightTerms, containsAll(['good', 'morning']));
    });

    test('a quoted last term is not a prefix', () {
      expect(parseSearchText('"good morning"').ftsTerms, ['"good morning"']);
    });

    test('symbol-only tokens such as emoji become literals', () {
      final parsed = parseSearchText('😀');

      expect(parsed.ftsExpression, isNull);
      expect(parsed.literals, ['😀']);
      expect(parsed.highlightTerms, ['😀']);
      expect(parsed.isEmpty, isFalse);
    });

    test('mixed words and emoji use both mechanisms', () {
      final parsed = parseSearchText('great 😀');

      expect(parsed.ftsTerms, ['"great"']);
      expect(parsed.literals, ['😀']);
    });

    test('Unicode words are kept intact', () {
      final parsed = parseSearchText('سلام دوست');

      expect(parsed.ftsTerms, ['"سلام"', '"دوست"*']);
    });

    test('FTS operators and punctuation cannot escape the quoting', () {
      for (final input in ['AND OR NOT', 'NEAR(a b)', 'a OR', '*', '-x', 'col:value', '(', 'hello"']) {
        final parsed = parseSearchText(input);
        for (final term in parsed.ftsTerms) {
          expect(term.startsWith('"'), isTrue, reason: input);
        }
      }
    });

    test('inner quotes are escaped', () {
      final parsed = parseSearchText('a"b');

      expect(parsed.ftsTerms.every((t) => RegExp(r'^"[^"]*"\*?$').hasMatch(t)), isTrue);
    });

    test('blank input is empty', () {
      expect(parseSearchText('').isEmpty, isTrue);
      expect(parseSearchText('   ').isEmpty, isTrue);
      expect(parseSearchText('""').isEmpty, isTrue);
    });

    test('caps the number of terms and the input length', () {
      final many = parseSearchText(List.generate(40, (i) => 'w$i').join(' '));
      final long = parseSearchText('a' * 1000);

      expect(many.ftsTerms.length, 12);
      expect(long.ftsTerms.single.length, lessThanOrEqualTo(204));
    });
  });

  group('buildExcerpt', () {
    String joined(List<HighlightSegment> s) => s.map((e) => e.text).join();

    test('highlights matches case-insensitively', () {
      final segments = buildExcerpt('Hello World', ['world']);

      expect(segments.where((s) => s.match).map((s) => s.text), ['World']);
      expect(joined(segments), 'Hello World');
    });

    test('highlights several terms and occurrences', () {
      final segments = buildExcerpt('cat and dog and cat', ['cat', 'dog']);

      expect(segments.where((s) => s.match).map((s) => s.text), ['cat', 'dog', 'cat']);
    });

    test('centres long text on the first match with ellipses', () {
      final text = '${'lorem ipsum ' * 40}needle${' dolor sit' * 40}';
      final segments = buildExcerpt(text, ['needle']);

      expect(segments.first.text, '…');
      expect(segments.last.text, '…');
      expect(segments.any((s) => s.match && s.text == 'needle'), isTrue);
      expect(joined(segments).length, lessThan(200));
    });

    test('returns plain text when nothing matches or there are no terms', () {
      expect(buildExcerpt('hello', ['zzz']).any((s) => s.match), isFalse);
      expect(buildExcerpt('hello', const []).single.text, 'hello');
    });

    test('collapses whitespace and handles empty bodies', () {
      expect(joined(buildExcerpt('a\n\n  b', const [])), 'a b');
      expect(buildExcerpt('   ', const ['a']), isEmpty);
    });

    test('never splits an emoji surrogate pair', () {
      final text = '${'😀' * 60}needle${'😀' * 60}';
      final segments = buildExcerpt(text, ['needle'], lead: 41);

      for (final s in segments) {
        for (var i = 0; i < s.text.length; i++) {
          final unit = s.text.codeUnitAt(i);
          if (unit >= 0xDC00 && unit <= 0xDFFF) {
            expect(i > 0 && s.text.codeUnitAt(i - 1) >= 0xD800 && s.text.codeUnitAt(i - 1) <= 0xDBFF, isTrue);
          }
        }
      }
    });

    test('highlights emoji terms', () {
      final segments = buildExcerpt('great job 😀', ['😀']);

      expect(segments.where((s) => s.match).map((s) => s.text), ['😀']);
    });
  });
}
