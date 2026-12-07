import 'package:material_ui/material_ui.dart';

Color senderColor(String name, Brightness brightness) {
  var hash = 17;
  for (final unit in name.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(
    1,
    (hash % 360).toDouble(),
    0.55,
    brightness == Brightness.light ? 0.36 : 0.68,
  ).toColor();
}
