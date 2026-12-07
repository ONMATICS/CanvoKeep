import 'dart:convert';
import 'dart:io';

import 'package:chat_archive/features/settings/application/settings_providers.dart';
import 'package:chat_archive/features/settings/data/settings_store.dart';
import 'package:chat_archive/features/settings/domain/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../support/phase7_fakes.dart';

void main() {
  group('FileSettingsStore', () {
    late Directory tmp;
    late File file;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('wa_settings_test_');
      file = File(p.join(tmp.path, 'nested', 'settings.json'));
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('reads nothing when the file does not exist', () async {
      expect(await FileSettingsStore(file).read(), isEmpty);
    });

    test(
      'writes and reads back, creating folders and leaving no temp file',
      () async {
        final store = FileSettingsStore(file);

        await store.write({'a': 1, 'b': 'x'});
        await store.write({'a': 2, 'b': 'y'});

        expect(await store.read(), {'a': 2, 'b': 'y'});
        expect(File('${file.path}.tmp').existsSync(), isFalse);
      },
    );

    test('a corrupt file reads as empty instead of crashing', () async {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('{not json');

      expect(await FileSettingsStore(file).read(), isEmpty);
      expect(
        await loadAppSettings(FileSettingsStore(file)),
        const AppSettings(),
      );
    });

    test('a non-object JSON document reads as empty', () async {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode([1, 2, 3]));

      expect(await FileSettingsStore(file).read(), isEmpty);
    });
  });

  group('AppSettingsNotifier', () {
    late MemorySettingsStore store;

    ProviderContainer container([AppSettings initial = const AppSettings()]) {
      final c = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(store),
          initialSettingsProvider.overrideWithValue(initial),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() => store = MemorySettingsStore());

    test('starts from the loaded settings', () {
      final c = container(const AppSettings(themeMode: ThemeMode.dark));

      expect(c.read(appSettingsProvider).themeMode, ThemeMode.dark);
    });

    test('every change is persisted and survives an app restart', () async {
      final first = container();
      final notifier = first.read(appSettingsProvider.notifier);

      notifier
        ..setThemeMode(ThemeMode.dark)
        ..setAccent('ocean')
        ..setBubbleShape(BubbleShape.compact)
        ..setTextSize(MessageTextSize.large);
      await notifier.flush();

      final restored = await loadAppSettings(store);
      final second = container(restored);

      expect(second.read(appSettingsProvider), first.read(appSettingsProvider));
      expect(second.read(appSettingsProvider).themeMode, ThemeMode.dark);
      expect(second.read(appSettingsProvider).accentId, 'ocean');
    });

    test('choosing the system theme again is persisted too', () async {
      final c = container();
      final notifier = c.read(appSettingsProvider.notifier);

      notifier.setThemeMode(ThemeMode.dark);
      await notifier.flush();
      notifier.setThemeMode(ThemeMode.system);
      await notifier.flush();

      expect((await loadAppSettings(store)).themeMode, ThemeMode.system);
    });

    test('unchanged values are not written again', () async {
      final c = container();
      final notifier = c.read(appSettingsProvider.notifier);

      notifier.setThemeMode(ThemeMode.system);
      notifier.setAccent('emerald');
      await notifier.flush();

      expect(store.writes, 0);
    });

    test('rapid changes finish with the last value on disk', () async {
      final c = container();
      final notifier = c.read(appSettingsProvider.notifier);

      for (final mode in [
        ThemeMode.dark,
        ThemeMode.light,
        ThemeMode.dark,
        ThemeMode.light,
      ]) {
        notifier.setThemeMode(mode);
      }
      await notifier.flush();

      expect((await loadAppSettings(store)).themeMode, ThemeMode.light);
    });

    test(
      'a failing write is reported without reverting the in-memory setting',
      () async {
        store.failWith = const FileSystemException('disk full');
        final c = container();
        final notifier = c.read(appSettingsProvider.notifier);

        await expectLater(
          notifier.setThemeMode(ThemeMode.dark),
          throwsA(isA<FileSystemException>()),
        );

        expect(c.read(appSettingsProvider).themeMode, ThemeMode.dark);
      },
    );
  });
}
