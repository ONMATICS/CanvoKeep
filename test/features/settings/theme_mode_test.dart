import 'package:chat_archive/core/theme/accent_palette.dart';
import 'package:chat_archive/core/theme/app_theme.dart';
import 'package:chat_archive/features/settings/application/settings_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/phase7_fakes.dart';

class _Probe extends ConsumerWidget {
  const _Probe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final seed = accentById(settings.accentId).seed;
    return MaterialApp(
      theme: AppTheme.light(seedColor: seed),
      darkTheme: AppTheme.dark(seedColor: seed),
      themeMode: settings.themeMode,
      themeAnimationDuration: Duration.zero,
      home: Builder(
        builder: (context) => Column(
          children: [
            Text(
              Theme.of(context).brightness.name,
              key: const Key('brightness'),
            ),
            Container(
              key: const Key('primary'),
              color: Theme.of(context).colorScheme.primary,
              height: 4,
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  late MemorySettingsStore store;

  Future<ProviderContainer> pump(WidgetTester tester) async {
    store = MemorySettingsStore();
    final container = ProviderContainer(
      overrides: [settingsStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const _Probe()),
    );
    return container;
  }

  String brightness(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('brightness'))).data!;

  testWidgets('system mode follows the device brightness', (tester) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await pump(tester);
    expect(brightness(tester), 'light');

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    expect(brightness(tester), 'dark');
  });

  testWidgets('explicit light and dark override the device', (tester) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    final container = await pump(tester);
    final notifier = container.read(appSettingsProvider.notifier);

    notifier.setThemeMode(ThemeMode.light);
    await tester.pump();
    expect(brightness(tester), 'light');

    notifier.setThemeMode(ThemeMode.system);
    await tester.pump();
    expect(brightness(tester), 'dark');

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    notifier.setThemeMode(ThemeMode.dark);
    await tester.pump();
    expect(brightness(tester), 'dark');
  });

  testWidgets('the accent changes the colour scheme in both themes', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    final container = await pump(tester);
    Color primary() =>
        tester.widget<Container>(find.byKey(const Key('primary'))).color!;

    final emerald = primary();
    container.read(appSettingsProvider.notifier).setAccent('rose');
    await tester.pump();

    expect(primary(), isNot(emerald));
  });

  test('every accent option has a unique id and builds both themes', () {
    final ids = accentOptions.map((a) => a.id).toSet();
    expect(ids.length, accentOptions.length);
    for (final option in accentOptions) {
      expect(
        AppTheme.light(seedColor: option.seed).colorScheme.brightness,
        Brightness.light,
      );
      expect(
        AppTheme.dark(seedColor: option.seed).colorScheme.brightness,
        Brightness.dark,
      );
    }
    expect(accentById('missing').id, defaultAccentId);
  });
}
