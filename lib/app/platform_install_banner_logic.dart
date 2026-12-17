enum InstallBannerTarget { android, ios }

class InstallBannerEnvironment {
  const InstallBannerEnvironment({
    required this.userAgent,
    required this.platform,
    required this.maxTouchPoints,
    required this.isStandalone,
  });

  final String userAgent;
  final String platform;
  final int maxTouchPoints;
  final bool isStandalone;
}

InstallBannerTarget? resolveInstallBannerTarget(
  InstallBannerEnvironment environment,
) {
  if (environment.isStandalone) return null;

  final isIOS = RegExp(
    r'iPhone|iPad|iPod',
    caseSensitive: false,
  ).hasMatch(environment.userAgent);
  final isIPadOS =
      environment.platform == 'MacIntel' && environment.maxTouchPoints > 1;
  if (isIOS || isIPadOS) return InstallBannerTarget.ios;

  if (RegExp(
        r'Android',
        caseSensitive: false,
      ).hasMatch(environment.userAgent) &&
      !RegExp(
        r'Windows Phone',
        caseSensitive: false,
      ).hasMatch(environment.userAgent)) {
    return InstallBannerTarget.android;
  }
  return null;
}

String? validatedAndroidApkUrl(String configuredUrl) {
  final uri = Uri.tryParse(configuredUrl);
  if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
    return null;
  }
  final path = uri.pathSegments;
  final isReleaseAsset =
      path.length >= 6 &&
      path[0] == 'ONMATICS' &&
      path[1] == 'CanvoKeep' &&
      path[2] == 'releases' &&
      (path[3] == 'download' ||
          (path[3] == 'latest' && path[4] == 'download')) &&
      path.last.isNotEmpty;
  if (!isReleaseAsset || uri.hasFragment) {
    return null;
  }
  return configuredUrl;
}
