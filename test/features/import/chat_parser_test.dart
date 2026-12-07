import 'package:flutter_test/flutter_test.dart';
// Adjust to your package name and path.
import 'package:chat_archive/features/import/domain/chat_parser.dart';

List<ParsedMessage> parse(String text, {ChatParser? parser}) =>
    (parser ?? const ChatParser()).parse(text.split('\n')).toList();

void main() {
  test('parses M/D/YY 12-hour timestamps', () {
    final m = parse('6/22/26, 3:53 PM - Epilogue 📜: .').single;
    expect(m.sentAt, DateTime.utc(2026, 6, 22, 15, 53));
    expect(m.sender, 'Epilogue 📜');
    expect(m.body, '.');
  });

  test('handles 12 AM and 12 PM', () {
    final ms = parse('6/28/26, 12:51 AM - A: x\n6/29/26, 12:37 PM - A: y');
    expect(ms[0].sentAt.hour, 0);
    expect(ms[1].sentAt.hour, 12);
  });

  test('accepts narrow no-break space before AM/PM', () {
    final m = parse('6/22/26, 3:53\u202fPM - A: hi').single;
    expect(m.sentAt.hour, 15);
  });

  test('multiline message stays one message', () {
    final ms = parse(
      '8/21/26, 10:17 PM - A: first line\n\n• bullet\nlast 👇\n'
      '8/22/26, 9:10 PM - A: .',
    );
    expect(ms, hasLength(2));
    expect(ms[0].body, 'first line\n\n• bullet\nlast 👇');
  });

  test('system notifications have no sender', () {
    final ms = parse(
      '6/17/26, 11:25 AM - Messages and calls are end-to-end encrypted. '
      'Only people in this chat can read, listen to, or share them.\n'
      '11/20/26, 4:15 PM - You scheduled a message',
    );
    expect(ms.every((m) => m.isSystem && m.sender == null), isTrue);
  });

  test('empty messages', () {
    final ms = parse('10/30/26, 12:32 PM - A: \n11/10/26, 4:52 PM - A:');
    expect(ms.every((m) => m.isEmpty && m.sender == 'A'), isTrue);
  });

  test('emoji and URLs preserved', () {
    final ms = parse(
      '7/26/26, 10:28 PM - A: 😟😟\n6/29/26, 3:00 PM - A: https://x.onrender.com',
    );
    expect(ms[0].body, '😟😟');
    expect(ms[1].body, 'https://x.onrender.com');
  });

  test('attachment reference extracted', () {
    final m = parse(
      '7/2/26, 12:49 AM - A: PTT-20260702-WA0000.opus (file attached)',
    ).single;
    expect(m.attachmentName, 'PTT-20260702-WA0000.opus');
    expect(m.body, isEmpty);
  });

  test('filename repeated on next line is not a caption', () {
    final m = parse(
      '11/20/26, 7:57 PM - A: Pef piema details (1).xlsx (file attached)\n'
      'Pef piema details (1).xlsx',
    ).single;
    expect(m.attachmentName, 'Pef piema details (1).xlsx');
    expect(m.body, isEmpty);
  });

  test('caption after attachment is kept', () {
    final m = parse('7/28/26, 9:35 PM - A: a.pdf (file attached)\nsee this').single;
    expect(m.body, 'see this');
  });

  test('seq is monotonic for identical timestamps', () {
    final ms = parse(
      '7/26/26, 10:28 PM - A: 😜\n7/26/26, 10:28 PM - A: 🤪\n7/26/26, 10:28 PM - A: 😝',
    );
    expect(ms.map((m) => m.seq), [0, 1, 2]);
  });

  test('detects day-first and parses accordingly', () {
    const text = '22/06/2026, 15:53 - A: hi\n01/07/2026, 09:00 - A: yo';
    final order = ChatParser.detectDateOrder(text.split('\n'));
    expect(order, DateOrder.dayFirst);
    final ms = parse(text, parser: ChatParser(dateOrder: order));
    expect(ms[1].sentAt, DateTime.utc(2026, 7, 1, 9));
  });

  test('iOS bracket format', () {
    final m = parse('[6/22/26, 3:53:10 PM] A: hello\n').first;
    expect(m.sentAt, DateTime.utc(2026, 6, 22, 15, 53, 10));
    expect(m.body, 'hello');
  });

  test('media omitted', () {
    final m = parse('6/22/26, 3:53 PM - A: <Media omitted>').single;
    expect(m.mediaOmitted, isTrue);
  });

  test('large input streams without error', () {
    final buf = StringBuffer();
    for (var i = 0; i < 100000; i++) {
      buf.writeln('6/22/26, 3:53 PM - A: msg $i');
    }
    var n = 0;
    for (final _ in const ChatParser().parse(buf.toString().split('\n'))) {
      n++;
    }
    expect(n, 100000);
  });
}
