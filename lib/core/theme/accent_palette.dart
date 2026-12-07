import 'package:material_ui/material_ui.dart';

class AccentOption {
  const AccentOption(this.id, this.label, this.seed);

  final String id;
  final String label;
  final Color seed;
}

const defaultAccentId = 'emerald';

const accentOptions = [
  AccentOption('emerald', 'Emerald', Color(0xFF00A884)),
  AccentOption('ocean', 'Ocean', Color(0xFF1E6FD9)),
  AccentOption('violet', 'Violet', Color(0xFF6B4EE6)),
  AccentOption('amber', 'Amber', Color(0xFFC77700)),
  AccentOption('rose', 'Rose', Color(0xFFD6336C)),
  AccentOption('slate', 'Slate', Color(0xFF51606F)),
];

AccentOption accentById(String? id) {
  for (final option in accentOptions) {
    if (option.id == id) return option;
  }
  return accentOptions.first;
}
