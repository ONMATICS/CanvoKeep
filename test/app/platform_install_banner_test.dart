import 'package:chat_archive/app/install_banner_content.dart';
import 'package:chat_archive/app/platform_install_banner_logic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBannerStore implements InstallBannerStore {
  bool dismissed = false;

  @override
  void dismiss() => dismissed = true;

  @override
  bool wasDismissed() => dismissed;
}

const _apkUrl =
    'https://github.com/ONMATICS/CanvoKeep/releases/download/v1/Canvokeep.apk';

void main() {
  test('only Android and iOS mobile browsers receive install banners', () {
    expect(
      resolveInstallBannerTarget(
        const InstallBannerEnvironment(
          userAgent: 'Mozilla/5.0 (Linux; Android 15)',
          platform: 'Linux armv8l',
          maxTouchPoints: 5,
          isStandalone: false,
        ),
      ),
      InstallBannerTarget.android,
    );
    expect(
      resolveInstallBannerTarget(
        const InstallBannerEnvironment(
          userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0)',
          platform: 'iPhone',
          maxTouchPoints: 5,
          isStandalone: false,
        ),
      ),
      InstallBannerTarget.ios,
    );
    expect(
      resolveInstallBannerTarget(
        const InstallBannerEnvironment(
          userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X)',
          platform: 'MacIntel',
          maxTouchPoints: 5,
          isStandalone: false,
        ),
      ),
      InstallBannerTarget.ios,
    );
    expect(
      resolveInstallBannerTarget(
        const InstallBannerEnvironment(
          userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
          platform: 'Win32',
          maxTouchPoints: 0,
          isStandalone: false,
        ),
      ),
      isNull,
    );
    expect(
      resolveInstallBannerTarget(
        const InstallBannerEnvironment(
          userAgent: 'Mozilla/5.0 (Linux; Android 15)',
          platform: 'Linux armv8l',
          maxTouchPoints: 5,
          isStandalone: true,
        ),
      ),
      isNull,
    );
  });

  test('APK configuration accepts direct CanvoKeep release assets only', () {
    expect(validatedAndroidApkUrl(_apkUrl), _apkUrl);
    expect(
      validatedAndroidApkUrl(
        'https://github.com/ONMATICS/CanvoKeep/releases/latest/download/app.apk',
      ),
      'https://github.com/ONMATICS/CanvoKeep/releases/latest/download/app.apk',
    );
    expect(
      validatedAndroidApkUrl(
        'https://github.com/ONMATICS/Other/releases/latest/download/app.apk',
      ),
      isNull,
    );
    expect(
      validatedAndroidApkUrl(
        'http://github.com/ONMATICS/CanvoKeep/releases/latest/download/app.apk',
      ),
      isNull,
    );
    expect(validatedAndroidApkUrl(''), isNull);
  });

  testWidgets('iPhone instructions do not offer APK downloads', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InstallationBannerContent(
            target: InstallBannerTarget.ios,
            store: _MemoryBannerStore(),
            onDownload: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Install Canvokeep'), findsOneWidget);
    expect(
      find.text('In Safari, tap Share, then Add to Home Screen.'),
      findsOneWidget,
    );
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('configured APK link launches and dismissal persists', (
    tester,
  ) async {
    final store = _MemoryBannerStore();
    String? downloaded;
    Widget banner() => MaterialApp(
      home: Scaffold(
        body: InstallationBannerContent(
          target: InstallBannerTarget.android,
          apkUrl: _apkUrl,
          store: store,
          onDownload: (url) => downloaded = url,
        ),
      ),
    );

    await tester.pumpWidget(banner());
    await tester.tap(find.byType(FilledButton));
    expect(downloaded, _apkUrl);

    await tester.tap(find.byTooltip('Dismiss install banner'));
    await tester.pump();
    expect(find.text('Install Android App'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(banner());
    expect(find.text('Install Android App'), findsNothing);
  });

  testWidgets('banner remains compact at common responsive widths', (
    tester,
  ) async {
    final store = _MemoryBannerStore();
    for (final width in [390.0, 430.0, 800.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                InstallationBannerContent(
                  target: InstallBannerTarget.ios,
                  store: store,
                  onDownload: (_) {},
                ),
                const Expanded(child: Center(child: Text('Conversation'))),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
