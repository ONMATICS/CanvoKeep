const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String formatChatListDate(DateTime? value, {DateTime? now}) {
  if (value == null) return '';
  final reference = now ?? DateTime.now();
  final diff = _dayDifference(reference, value);

  if (diff == 0) return formatClock(value);
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return _weekdays[value.weekday - 1];
  final base = '${value.day} ${_months[value.month - 1]}';
  return value.year == reference.year ? base : '$base ${value.year}';
}

String formatDateDivider(DateTime value, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final diff = _dayDifference(reference, value);

  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return _weekdays[value.weekday - 1];
  return '${value.day} ${_monthsLong[value.month - 1]} ${value.year}';
}

String formatFullDate(DateTime value) =>
    '${value.day} ${_monthsLong[value.month - 1]} ${value.year}, ${formatClock(value)}';

String formatClock(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final minute = value.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${value.hour < 12 ? 'AM' : 'PM'}';
}

String formatCount(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

String formatCompactCount(int value) {
  if (value < 1000) return '$value';
  if (value < 1000000) return _trim(value / 1000, 'K');
  return _trim(value / 1000000, 'M');
}

String formatFileSize(int? bytes) {
  if (bytes == null || bytes < 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(bytes < 10 * 1024 ? 1 : 0)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

int _dayDifference(DateTime reference, DateTime value) {
  final day = DateTime(value.year, value.month, value.day);
  final today = DateTime(reference.year, reference.month, reference.day);
  return today.difference(day).inDays;
}

String _trim(double v, String suffix) {
  final text = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}$suffix';
}
