const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String formatShortDate(DateTime value) => '${value.day} ${_months[value.month - 1]} ${value.year}';

String formatDateRangeLabel(DateTime? from, DateTime? to) {
  if (from != null && to != null) {
    if (from.year == to.year && from.month == to.month && from.day == to.day) {
      return formatShortDate(from);
    }
    return '${formatShortDate(from)} – ${formatShortDate(to)}';
  }
  if (from != null) return 'From ${formatShortDate(from)}';
  if (to != null) return 'Until ${formatShortDate(to)}';
  return 'Any date';
}
