String? webInitialLocation;

String appRoutePath(String basePath, String browserPath) {
  final normalizedBasePath = basePath.endsWith('/') ? basePath : '$basePath/';
  if (browserPath == basePath || browserPath == normalizedBasePath) {
    return '/';
  }
  if (!browserPath.startsWith(normalizedBasePath)) {
    return browserPath;
  }
  return browserPath.substring(normalizedBasePath.length - 1);
}
