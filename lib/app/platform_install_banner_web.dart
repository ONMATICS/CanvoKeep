import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

import 'install_banner_content.dart';
import 'platform_install_banner_logic.dart';

const _androidApkUrl = String.fromEnvironment('CANVOKEEP_ANDROID_APK_URL');
const _dismissedKey = 'canvokeep.install-banner-dismissed.v1';

class PlatformInstallBanner extends StatelessWidget {
  const PlatformInstallBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final navigator = web.window.navigator;
    final target = resolveInstallBannerTarget(
      InstallBannerEnvironment(
        userAgent: navigator.userAgent,
        platform: navigator.platform,
        maxTouchPoints: navigator.maxTouchPoints,
        isStandalone: web.window
            .matchMedia('(display-mode: standalone)')
            .matches,
      ),
    );
    if (target == null) return const SizedBox.shrink();

    final apkUrl = target == InstallBannerTarget.android
        ? validatedAndroidApkUrl(_androidApkUrl)
        : null;
    return InstallationBannerContent(
      key: ValueKey(target),
      target: target,
      apkUrl: apkUrl,
      store: const _BrowserInstallBannerStore(),
      onDownload: (url) async {
        final launched = await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.platformDefault,
        );
        if (!launched) {
          throw StateError('Could not open the configured Canvokeep APK URL.');
        }
      },
    );
  }
}

class _BrowserInstallBannerStore implements InstallBannerStore {
  const _BrowserInstallBannerStore();

  @override
  bool wasDismissed() {
    try {
      return web.window.localStorage.getItem(_dismissedKey) == 'true';
    } catch (error) {
      developer.log(
        'Could not read the install banner preference.',
        error: error,
        name: 'Canvokeep.installBanner',
      );
      return false;
    }
  }

  @override
  void dismiss() {
    try {
      web.window.localStorage.setItem(_dismissedKey, 'true');
    } catch (error) {
      developer.log(
        'Could not save the install banner preference.',
        error: error,
        name: 'Canvokeep.installBanner',
      );
    }
  }
}
