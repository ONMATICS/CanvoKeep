import 'package:material_ui/material_ui.dart';

class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.name, this.radius = 26});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
    final background = HSLColor.fromAHSL(
      1,
      _hue(trimmed).toDouble(),
      0.42,
      brightness == Brightness.light ? 0.45 : 0.36,
    ).toColor();

    return CircleAvatar(
      radius: radius,
      backgroundColor: background,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  static int _hue(String value) {
    var hash = 7;
    for (final unit in value.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash % 360;
  }
}
