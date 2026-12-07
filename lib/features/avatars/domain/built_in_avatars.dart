import 'package:material_ui/material_ui.dart';

class BuiltInAvatar {
  const BuiltInAvatar(this.id, this.label, this.icon, this.color);

  final String id;
  final String label;
  final IconData icon;
  final Color color;
}

const builtInAvatars = [
  BuiltInAvatar('paw', 'Paw', Icons.pets, Color(0xFF8D5A3B)),
  BuiltInAvatar('leaf', 'Leaf', Icons.eco, Color(0xFF3E8E5A)),
  BuiltInAvatar('star', 'Star', Icons.star_rounded, Color(0xFFC98A00)),
  BuiltInAvatar('bolt', 'Bolt', Icons.bolt, Color(0xFF3F5FD1)),
  BuiltInAvatar('heart', 'Heart', Icons.favorite, Color(0xFFC2415F)),
  BuiltInAvatar('coffee', 'Coffee', Icons.coffee, Color(0xFF7A5230)),
  BuiltInAvatar('music', 'Music', Icons.music_note, Color(0xFF7A47C4)),
  BuiltInAvatar('games', 'Games', Icons.sports_esports, Color(0xFF2C7FA8)),
  BuiltInAvatar('book', 'Book', Icons.menu_book, Color(0xFF5B6B7A)),
  BuiltInAvatar('rocket', 'Rocket', Icons.rocket_launch, Color(0xFFD4543A)),
  BuiltInAvatar('sun', 'Sun', Icons.wb_sunny, Color(0xFFD08A1D)),
  BuiltInAvatar('moon', 'Moon', Icons.nightlight_round, Color(0xFF45509A)),
];

BuiltInAvatar? builtInAvatarById(String? id) {
  for (final avatar in builtInAvatars) {
    if (avatar.id == id) return avatar;
  }
  return null;
}
