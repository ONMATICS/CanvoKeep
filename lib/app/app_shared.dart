import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/accent_palette.dart';
import '../core/theme/app_theme.dart';
import '../features/settings/application/settings_providers.dart';
import '../features/settings/domain/app_settings.dart';
import 'app_lock_gate.dart';
import 'platform_install_banner.dart';
import 'providers.dart';
import 'router.dart';

class SharedApp extends ConsumerWidget {
  const SharedApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initialization = ref.watch(appInitializationProvider);
    final settings = ref.watch(appSettingsProvider);

    return initialization.when(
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
        theme: AppTheme.light(seedColor: accentById(settings.accentId).seed),
        darkTheme: AppTheme.dark(seedColor: accentById(settings.accentId).seed),
        themeMode: settings.themeMode,
        routerConfig: ref.watch(routerProvider),
        builder: (context, child) => AppLockGate(
          child: Column(
            children: [
              const PlatformInstallBanner(),
              Expanded(
                child: ResponsiveFrame(child: child ?? const SizedBox.shrink()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _shell(AppSettings settings, Widget home) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(seedColor: accentById(settings.accentId).seed),
    darkTheme: AppTheme.dark(seedColor: accentById(settings.accentId).seed),
    themeMode: settings.themeMode,
    home: AppLockGate(
      child: Column(
        children: [
          const PlatformInstallBanner(),
          Expanded(child: ResponsiveFrame(child: home)),
        ],
      ),
    ),
  );
}

class ResponsiveFrame extends StatelessWidget {
  const ResponsiveFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) return child;
        return ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
