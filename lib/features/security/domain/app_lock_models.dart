import 'dart:convert';
import 'package:flutter/foundation.dart';

/// Fixed PIN length used by setup, verification and the PIN pad UI.
const int kPinLength = 6;

enum AutoLockDelay {
  immediately(Duration.zero, 'Immediately'),
  seconds15(Duration(seconds: 15), 'After 15 seconds'),
  seconds30(Duration(seconds: 30), 'After 30 seconds'),
  minute1(Duration(minutes: 1), 'After 1 minute'),
  minutes5(Duration(minutes: 5), 'After 5 minutes');

  const AutoLockDelay(this.duration, this.label);

  final Duration duration;
  final String label;

  static AutoLockDelay fromName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return AutoLockDelay.immediately;
  }
}

/// Non-secret app-lock configuration, persisted in secure storage so it cannot
/// be flipped by editing a plain preferences file.
@immutable
class AppLockSettings {
  const AppLockSettings({
    this.enabled = false,
    this.biometricEnabled = false,
    this.autoLockDelay = AutoLockDelay.immediately,
    this.biometricSignature,
  });

  final bool enabled;
  final bool biometricEnabled;
  final AutoLockDelay autoLockDelay;

  /// Fingerprint of the biometric types present when biometric unlock was
  /// enabled. A mismatch later means the device biometric setup changed.
  final String? biometricSignature;

  AppLockSettings copyWith({
    bool? enabled,
    bool? biometricEnabled,
    AutoLockDelay? autoLockDelay,
    String? biometricSignature,
    bool clearBiometricSignature = false,
  }) {
    return AppLockSettings(
      enabled: enabled ?? this.enabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      autoLockDelay: autoLockDelay ?? this.autoLockDelay,
      biometricSignature: clearBiometricSignature
          ? null
          : (biometricSignature ?? this.biometricSignature),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': 1,
        'enabled': enabled,
        'biometric': biometricEnabled,
        'delay': autoLockDelay.name,
        'bioSig': biometricSignature,
      };

  factory AppLockSettings.fromJson(Map<String, dynamic> json) {
    return AppLockSettings(
      enabled: json['enabled'] == true,
      biometricEnabled: json['biometric'] == true,
      autoLockDelay: AutoLockDelay.fromName(json['delay']),
      biometricSignature: json['bioSig'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppLockSettings &&
      other.enabled == enabled &&
      other.biometricEnabled == biometricEnabled &&
      other.autoLockDelay == autoLockDelay &&
      other.biometricSignature == biometricSignature;

  @override
  int get hashCode =>
      Object.hash(enabled, biometricEnabled, autoLockDelay, biometricSignature);
}

/// PBKDF2 verification material. Never contains the PIN.
@immutable
class PinRecord {
  const PinRecord({
    required this.iterations,
    required this.salt,
    required this.hash,
  });

  static const String kdfName = 'pbkdf2-hmac-sha256';

  final int iterations;
  final Uint8List salt;
  final Uint8List hash;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': 1,
        'kdf': kdfName,
        'iter': iterations,
        'salt': base64Encode(salt),
        'hash': base64Encode(hash),
      };

  factory PinRecord.fromJson(Map<String, dynamic> json) {
    final iterations = json['iter'];
    final salt = json['salt'];
    final hash = json['hash'];
    if (json['kdf'] != kdfName ||
        iterations is! int ||
        iterations <= 0 ||
        salt is! String ||
        hash is! String) {
      throw const FormatException('Invalid PIN record');
    }
    return PinRecord(
      iterations: iterations,
      salt: Uint8List.fromList(base64Decode(salt)),
      hash: Uint8List.fromList(base64Decode(hash)),
    );
  }

  @override
  String toString() => 'PinRecord(<redacted>)';
}

/// Persisted failed-attempt counter and the lockout it triggered.
@immutable
class AttemptState {
  const AttemptState({
    this.failedAttempts = 0,
    this.lockoutStartedAtMs = 0,
    this.lockoutDurationMs = 0,
  });

  static const AttemptState none = AttemptState();

  final int failedAttempts;
  final int lockoutStartedAtMs;
  final int lockoutDurationMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': 1,
        'failed': failedAttempts,
        'start': lockoutStartedAtMs,
        'dur': lockoutDurationMs,
      };

  factory AttemptState.fromJson(Map<String, dynamic> json) {
    int read(String key) => json[key] is int ? json[key] as int : 0;
    return AttemptState(
      failedAttempts: read('failed'),
      lockoutStartedAtMs: read('start'),
      lockoutDurationMs: read('dur'),
    );
  }
}

/// What the device reports about biometric authentication.
@immutable
class BiometricStatus {
  const BiometricStatus({
    required this.supported,
    required this.enrolled,
    this.types = const <String>[],
  });

  static const BiometricStatus none =
      BiometricStatus(supported: false, enrolled: false);

  final bool supported;
  final bool enrolled;

  /// Names of BiometricType values (face, fingerprint, strong, weak, iris).
  final List<String> types;

  bool get usable => supported && enrolled;

  String get signature {
    final sorted = <String>[...types]..sort();
    return sorted.join(',');
  }

  bool get hasFace => types.contains('face');
  bool get hasFingerprint => types.contains('fingerprint');
}

/// Platform-appropriate label for the biometric toggle.
String biometricLabel(BiometricStatus status, TargetPlatform platform) {
  if (platform == TargetPlatform.iOS) {
    if (status.hasFace && !status.hasFingerprint) return 'Face ID';
    if (status.hasFingerprint && !status.hasFace) return 'Touch ID';
  }
  return 'Biometric unlock';
}
