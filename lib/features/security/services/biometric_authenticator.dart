import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../domain/app_lock_models.dart';

enum BiometricOutcome { success, cancelled, failed, lockedOut, unavailable }

class BiometricResult {
  const BiometricResult(this.outcome, [this.message]);

  final BiometricOutcome outcome;

  /// User-facing explanation for failed / lockedOut / unavailable.
  final String? message;

  bool get isSuccess => outcome == BiometricOutcome.success;
}

abstract class BiometricAuthenticator {
  Future<BiometricStatus> status();
  Future<BiometricResult> authenticate({required String reason});
}

/// Production implementation on top of `local_auth` 3.x.
///
/// `biometricOnly: true` means the device passcode is NOT accepted as a
/// substitute. The Canvokeep PIN is the only fallback, so someone who knows the
/// phone passcode cannot open the archive.
class LocalAuthBiometricAuthenticator implements BiometricAuthenticator {
  LocalAuthBiometricAuthenticator([LocalAuthentication? auth])
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<BiometricStatus> status() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      final types = await _auth.getAvailableBiometrics();
      return BiometricStatus(
        supported: supported,
        enrolled: canCheck && types.isNotEmpty,
        types: types.map((t) => t.name).toList(growable: false),
      );
    } on Object {
      return BiometricStatus.none;
    }
  }

  @override
  Future<BiometricResult> authenticate({required String reason}) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: false,
      );
      return ok
          ? const BiometricResult(BiometricOutcome.success)
          : const BiometricResult(
              BiometricOutcome.failed,
              'Biometric authentication did not succeed. Use your PIN instead.',
            );
    } on LocalAuthException catch (e) {
      return mapErrorCode(e.code.name);
    } on PlatformException catch (e) {
      return mapErrorCode(e.code);
    } on Object {
      return const BiometricResult(
        BiometricOutcome.failed,
        'Biometric authentication failed. Use your PIN instead.',
      );
    }
  }

  /// Maps `LocalAuthExceptionCode` names (and legacy PlatformException codes)
  /// to clear, actionable messages. Matching on names keeps this resilient to
  /// enum additions in future `local_auth` releases.
  static BiometricResult mapErrorCode(String code) {
    switch (code) {
      case 'userCanceled':
      case 'systemCanceled':
      case 'userRequestedFallback':
        return const BiometricResult(BiometricOutcome.cancelled);
      case 'biometricLockout':
      case 'LockedOut':
      case 'PermanentlyLockedOut':
        return const BiometricResult(
          BiometricOutcome.lockedOut,
          'Biometrics are locked on this device. Unlock the phone with its '
          'passcode, or use your Canvokeep PIN.',
        );
      case 'temporaryLockout':
        return const BiometricResult(
          BiometricOutcome.lockedOut,
          'Too many biometric attempts. Try again shortly or use your PIN.',
        );
      case 'noBiometricsEnrolled':
      case 'NotEnrolled':
        return const BiometricResult(
          BiometricOutcome.unavailable,
          'No fingerprint or face is enrolled on this device. Use your PIN.',
        );
      case 'noBiometricHardware':
      case 'biometricHardwareTemporarilyUnavailable':
      case 'NotAvailable':
        return const BiometricResult(
          BiometricOutcome.unavailable,
          'Biometric authentication is not available on this device right now.',
        );
      case 'noCredentialsSet':
      case 'PasscodeNotSet':
        return const BiometricResult(
          BiometricOutcome.unavailable,
          'Set a screen lock on this device to use biometrics. Use your PIN.',
        );
      default:
        return BiometricResult(
          BiometricOutcome.failed,
          'Biometric authentication failed ($code). Use your PIN instead.',
        );
    }
  }
}
