import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

import '../app/app.dart';
import '../app/providers.dart';
import '../data/storage/private_storage.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/data/settings_store.dart';
import '../features/security/application/app_lock_controller.dart';
import '../features/security/services/privacy_hardening.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  PaintingBinding.instance.imageCache
    ..maximumSize = 150
    ..maximumSizeBytes = 48 << 20;

  final storage = await PrivateStorage.open();
  final settingsStore = FileSettingsStore(
    File(p.join(storage.root.path, 'settings.json')),
  );
  final initialSettings = await loadAppSettings(settingsStore);
  final container = ProviderContainer(
    overrides: [
      privateStorageProvider.overrideWithValue(storage),
      settingsStoreProvider.overrideWithValue(settingsStore),
      initialSettingsProvider.overrideWithValue(initialSettings),
    ],
  );
  await container.read(appLockControllerProvider.notifier).initialize();
  await PrivacyHardening.applyAtStartup(
    platform: container.read(privacyPlatformProvider),
    privateEntities: <FileSystemEntity>[storage.root],
  );
  runApp(UncontrolledProviderScope(container: container, child: const App()));
}
