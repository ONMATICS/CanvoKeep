import 'package:material_ui/material_ui.dart';

import '../../../core/theme/accent_palette.dart';

enum BubbleShape {
  soft(12, 'Soft'),
  compact(6, 'Compact'),
  square(2, 'Square');

  const BubbleShape(this.radius, this.label);

  final double radius;
  final String label;
}

enum MessageTextSize {
  small(0.9, 'Small'),
  standard(1.0, 'Default'),
  large(1.15, 'Large');

  const MessageTextSize(this.scale, this.label);

  final double scale;
  final String label;
}

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.accentId = defaultAccentId,
    this.bubbleShape = BubbleShape.soft,
    this.textSize = MessageTextSize.standard,
  });

  final ThemeMode themeMode;
  final String accentId;
  final BubbleShape bubbleShape;
  final MessageTextSize textSize;

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? accentId,
    BubbleShape? bubbleShape,
    MessageTextSize? textSize,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      accentId: accentId ?? this.accentId,
      bubbleShape: bubbleShape ?? this.bubbleShape,
      textSize: textSize ?? this.textSize,
    );
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'themeMode': themeMode.name,
    'accent': accentId,
    'bubbleShape': bubbleShape.name,
    'textSize': textSize.name,
  };

  factory AppSettings.fromJson(Map<String, Object?> json) {
    final accent = json['accent'];
    return AppSettings(
      themeMode: _byName(ThemeMode.values, json['themeMode'], ThemeMode.system),
      accentId: accentById(accent is String ? accent : null).id,
      bubbleShape: _byName(
        BubbleShape.values,
        json['bubbleShape'],
        BubbleShape.soft,
      ),
      textSize: _byName(
        MessageTextSize.values,
        json['textSize'],
        MessageTextSize.standard,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.accentId == accentId &&
      other.bubbleShape == bubbleShape &&
      other.textSize == textSize;

  @override
  int get hashCode => Object.hash(themeMode, accentId, bubbleShape, textSize);

  static T _byName<T extends Enum>(List<T> values, Object? name, T fallback) {
    if (name is! String) return fallback;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}
