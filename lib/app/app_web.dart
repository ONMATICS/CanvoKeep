import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/storage/private_storage.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/data/settings_store_web.dart';
import 'app_shared.dart';
import 'providers.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  ProviderContainer? _container;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final storage = await PrivateStorage.open();
      final settingsStore = WebSettingsStore(storageKey: 'canvokeep.settings');
      final initialSettings = await loadAppSettings(settingsStore);
      final container = ProviderContainer(
        overrides: [
          privateStorageProvider.overrideWithValue(storage),
          settingsStoreProvider.overrideWithValue(settingsStore),
          initialSettingsProvider.overrideWithValue(initialSettings),
        ],
      );
      await container.read(appInitializationProvider.future);
      if (!mounted) {
        container.dispose();
        return;
      }
      setState(() => _container = container);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _container?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final container = _container;
    if (container != null) {
      return UncontrolledProviderScope(
        container: container,
        child: const SharedApp(),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'Canvokeep couldn’t start.\n$_error',
                    textAlign: TextAlign.center,
                  ),
                ),
        ),
      ),
    );
  }
}
