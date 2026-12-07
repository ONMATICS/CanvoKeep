import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/features/conversation/domain/message_text_utils.dart';

void main() {
  group('splitLinks', () {
    test('returns plain text untouched', () {
      final segments = splitLinks('no links here 😀');

      expect(segments, hasLength(1));
      expect(segments.single.isLink, isFalse);
    });

    test('extracts links and trims trailing punctuation', () {
      final segments = splitLinks('see https://a.com/x, and www.b.org.');

      expect(segments.map((s) => s.text), ['see ', 'https://a.com/x', ', and ', 'www.b.org', '.']);
      expect(segments[1].url, 'https://a.com/x');
      expect(segments[3].url, 'https://www.b.org');
    });

    test('ignores non-http schemes', () {
      expect(splitLinks('javascript:alert(1)').any((s) => s.isLink), isFalse);
      expect(splitLinks('file:///etc/passwd').any((s) => s.isLink), isFalse);
    });

    test('keeps links with query strings', () {
      final link = splitLinks('x https://youtu.be/abc?si=1&t=2').last;

      expect(link.url, 'https://youtu.be/abc?si=1&t=2');
    });
  });

  group('isRtlText', () {
    test('detects Arabic and Urdu', () {
      expect(isRtlText('مرحبا'), isTrue);
      expect(isRtlText('😀 آپ کیسے ہیں'), isTrue);
    });

    test('treats Latin text and neutral-only text as LTR', () {
      expect(isRtlText('Hello'), isFalse);
      expect(isRtlText('😀 hello مرحبا'), isFalse);
      expect(isRtlText('123 …'), isFalse);
    });
  });
}
