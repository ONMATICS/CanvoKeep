import 'package:flutter/services.dart';

/// Bridge to the small native privacy layer (see MainActivity.kt and
/// AppDelegate.swift). No third-party plugin and no network involved.
abstract class PrivacyPlatform {
  /// Android: toggles FLAG_SECURE (blocks screenshots and recents thumbnails).
  /// iOS: enables or disables the app-switcher cover.
  ///
  /// [lockEnabled] - app lock is on (or state is unknown, so fail closed).
  /// [locked]      - the lock gate is currently closed.
  Future<void> configure({required bool lockEnabled, required bool locked});

  /// iOS: marks a file or directory as excluded from iCloud / iTunes backups.
  /// Android: no-op (backup is disabled in the manifest).
  Future<void> excludeFromBackup(String path);
}

class MethodChannelPrivacyPlatform implements PrivacyPlatform {
  static const MethodChannel _channel = MethodChannel('com.onmatics/privacy');

  @override
  Future<void> configure({
    required bool lockEnabled,
    required bool locked,
  }) async {
    try {
      await _channel.invokeMethod<void>('configure', <String, bool>{
        'lockEnabled': lockEnabled,
        'locked': locked,
      });
    } on MissingPluginException {
      // Running on a platform without the native layer (tests, desktop).
    } on PlatformException {
      // Best effort. Lock enforcement itself is done in Dart.
    }
  }

  @override
  Future<void> excludeFromBackup(String path) async {
    try {
      await _channel.invokeMethod<void>('excludeFromBackup', <String, String>{
        'path': path,
      });
    } on MissingPluginException {
      // Not applicable on this platform.
    } on PlatformException {
      // Best effort; surfaced by the integration checklist, not by crashing.
    }
  }
}
