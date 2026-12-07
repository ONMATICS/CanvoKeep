import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/accent_palette.dart';
import '../core/theme/app_theme.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/domain/app_settings.dart';
import 'providers.dart';
import 'router.dart';
import '../features/security/application/app_lock_router.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final init = ref.watch(appInitializationProvider);
    final settings = ref.watch(appSettingsProvider);
    final accent = accentById(settings.accentId).seed;

    return init.when(
      loading: () => _shell(
        settings,
        const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (_, __) => _shell(
        settings,
        Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('The app couldn’t start.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => ref.invalidate(appInitializationProvider),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      data: (_) => MaterialApp.router(
        title: 'Canvokeep',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(seedColor: accent),
        darkTheme: AppTheme.dark(seedColor: accent),
        themeMode: settings.themeMode,
        routerConfig: ref.watch(routerProvider),
        builder: (context, child) =>
            AppLockGate(child: child ?? const SizedBox.shrink()),
      ),
    );
  }

  Widget _shell(AppSettings settings, Widget home) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(seedColor: accentById(settings.accentId).seed),
    darkTheme: AppTheme.dark(seedColor: accentById(settings.accentId).seed),
    themeMode: settings.themeMode,
    home: AppLockGate(child: home),
  );
}
