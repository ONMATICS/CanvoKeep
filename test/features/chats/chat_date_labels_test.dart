import 'package:chat_archive/core/utils/chat_date_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 6, 17, 14, 30);

  test('today shows the time', () {
    expect(
      formatChatTileDate(DateTime(2026, 6, 17, 9, 5), now: now),
      '9:05 AM',
    );
    expect(
      formatChatTileDate(DateTime(2026, 6, 17, 0, 10), now: now),
      '12:10 AM',
    );
    expect(
      formatChatTileDate(DateTime(2026, 6, 17, 12, 0), now: now),
      '12:00 PM',
    );
    expect(
      formatChatTileDate(DateTime(2026, 6, 17, 23, 59), now: now),
      '11:59 PM',
    );
  });

  test('yesterday and the past week use short names', () {
    expect(
      formatChatTileDate(DateTime(2026, 6, 16, 23), now: now),
      'Yesterday',
    );
    expect(formatChatTileDate(DateTime(2026, 6, 15, 8), now: now), 'Mon');
    expect(formatChatTileDate(DateTime(2026, 6, 11, 8), now: now), 'Thu');
  });

  test('older dates show day and month, adding the year when it differs', () {
    expect(formatChatTileDate(DateTime(2026, 6, 10, 8), now: now), '10 Jun');
    expect(formatChatTileDate(DateTime(2026, 1, 2, 8), now: now), '2 Jan');
    expect(
      formatChatTileDate(DateTime(2025, 12, 31, 8), now: now),
      '31 Dec 2025',
    );
  });

  test('a missing date is blank', () {
    expect(formatChatTileDate(null, now: now), '');
  });

  test('uses the wall-clock components of UTC export times', () {
    expect(
      formatChatTileDate(DateTime.utc(2026, 6, 17, 15, 53), now: now),
      '3:53 PM',
    );
  });
}
