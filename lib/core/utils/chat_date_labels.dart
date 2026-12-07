const _weekdaysShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatChatTileDate(DateTime? value, {DateTime? now}) {
  if (value == null) return '';
  final reference = now ?? DateTime.now();
  final day = DateTime(value.year, value.month, value.day);
  final today = DateTime(reference.year, reference.month, reference.day);
  final diff = today.difference(day).inDays;

  if (diff == 0) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${value.hour < 12 ? 'AM' : 'PM'}';
  }
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return _weekdaysShort[value.weekday - 1];

  final base = '${value.day} ${_monthsShort[value.month - 1]}';
  return value.year == reference.year ? base : '$base ${value.year}';
}
