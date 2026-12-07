import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Detects the first launch after a (re)install.
///
/// iOS Keychain entries survive app deletion, while the app sandbox does not.
/// Without this check a reinstalled app could find a stale PIN record from the
/// previous install and lock the user out of an empty archive. The marker file
/// lives in the app sandbox, so it disappears on uninstall; the Keychain
/// entries do not.
abstract class InstallMarker {
  /// Returns true exactly once per install.
  Future<bool> consumeFreshInstall();
}

class FileInstallMarker implements InstallMarker {
  @override
  Future<bool> consumeFreshInstall() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File(
        '${dir.path}${Platform.pathSeparator}.onmatics_install_marker',
      );
      if (await file.exists()) return false;
      await dir.create(recursive: true);
      await file.writeAsString('1', flush: true);
      return true;
    } on Object {
      return false;
    }
  }
}
