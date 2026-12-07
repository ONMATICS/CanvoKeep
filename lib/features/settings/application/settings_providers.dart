import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/settings_store.dart';
import '../domain/app_settings.dart';

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => throw UnimplementedError(
    'settingsStoreProvider must be overridden in main()',
  ),
);

final initialSettingsProvider = Provider<AppSettings>(
  (ref) => const AppSettings(),
);

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);

class AppSettingsNotifier extends Notifier<AppSettings> {
  Future<void> _lastWrite = Future.value();

  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  Future<void> setThemeMode(ThemeMode mode) =>
      _update(state.copyWith(themeMode: mode));

  Future<void> setAccent(String accentId) =>
      _update(state.copyWith(accentId: accentId));

  Future<void> setBubbleShape(BubbleShape shape) =>
      _update(state.copyWith(bubbleShape: shape));

  Future<void> setTextSize(MessageTextSize size) =>
      _update(state.copyWith(textSize: size));

  Future<void> flush() => _lastWrite;

  Future<void> _update(AppSettings next) {
    if (next == state) return Future<void>.value();
    state = next;
    final store = ref.read(settingsStoreProvider);
    final write = _lastWrite.then<void>(
      (_) => store.write(next.toJson()),
      onError: (Object _, StackTrace __) => store.write(next.toJson()),
    );
    _lastWrite = write;
    return write;
  }
}

Future<AppSettings> loadAppSettings(SettingsStore store) async =>
    AppSettings.fromJson(await store.read());
