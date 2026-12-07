import 'package:chat_archive/features/settings/domain/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults follow the system theme with the emerald accent', () {
    const settings = AppSettings();

    expect(settings.themeMode, ThemeMode.system);
    expect(settings.accentId, 'emerald');
    expect(settings.bubbleShape, BubbleShape.soft);
    expect(settings.textSize, MessageTextSize.standard);
  });

  test('round-trips through JSON', () {
    const settings = AppSettings(
      themeMode: ThemeMode.dark,
      accentId: 'violet',
      bubbleShape: BubbleShape.square,
      textSize: MessageTextSize.large,
    );

    expect(AppSettings.fromJson(settings.toJson()), settings);
  });

  test('unknown or malformed values fall back to defaults', () {
    final settings = AppSettings.fromJson({
      'themeMode': 'purple',
      'accent': 'neon',
      'bubbleShape': 42,
      'textSize': null,
    });

    expect(settings, const AppSettings());
    expect(AppSettings.fromJson({}), const AppSettings());
    expect(AppSettings.fromJson({'accent': 123}), const AppSettings());
  });

  test('bubble shapes and text sizes carry usable metrics', () {
    expect(BubbleShape.soft.radius, greaterThan(BubbleShape.compact.radius));
    expect(BubbleShape.compact.radius, greaterThan(BubbleShape.square.radius));
    expect(
      MessageTextSize.small.scale,
      lessThan(MessageTextSize.standard.scale),
    );
    expect(
      MessageTextSize.large.scale,
      greaterThan(MessageTextSize.standard.scale),
    );
  });

  test('copyWith changes only the requested field', () {
    const base = AppSettings(accentId: 'ocean');

    final changed = base.copyWith(themeMode: ThemeMode.light);

    expect(changed.themeMode, ThemeMode.light);
    expect(changed.accentId, 'ocean');
  });
}
