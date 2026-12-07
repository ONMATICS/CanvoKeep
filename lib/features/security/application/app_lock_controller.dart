import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_lock_repository.dart';
import '../data/pin_hasher.dart';
import '../data/secure_kv_store.dart';
import '../domain/app_lock_models.dart';
import '../services/biometric_authenticator.dart';
import '../services/install_marker.dart';
import '../services/privacy_platform.dart';

// ---------------------------------------------------------------------------
// Providers (override these in tests)
// ---------------------------------------------------------------------------

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final secureStoreProvider = Provider<SecureKeyValueStore>(
  (ref) => FlutterSecureKvStore(),
);

final pinHasherProvider = Provider<PinHasher>((ref) => const PinHasher());

final biometricAuthenticatorProvider = Provider<BiometricAuthenticator>(
  (ref) => LocalAuthBiometricAuthenticator(),
);

final privacyPlatformProvider = Provider<PrivacyPlatform>(
  (ref) => MethodChannelPrivacyPlatform(),
);

final installMarkerProvider = Provider<InstallMarker>(
  (ref) => FileInstallMarker(),
);

final appLockRepositoryProvider = Provider<AppLockRepository>(
  (ref) => AppLockRepository(ref.watch(secureStoreProvider)),
);

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

/// Extra time allowed when the app was backgrounded by a system picker or
/// permission dialog that the app itself started (see runExternalFlow).
const Duration kExternalFlowGrace = Duration(minutes: 2);

@immutable
class AppLockState {
  const AppLockState({
    this.initialized = false,
    this.storageFailure = false,
    this.settings = const AppLockSettings(),
    this.isLocked = true,
    this.failedAttempts = 0,
    this.lockoutUntil,
    this.biometric = BiometricStatus.none,
    this.biometricPromptNonce = 0,
    this.biometricDisabledByChange = false,
  });

  final bool initialized;

  /// Secure storage could not be read or held inconsistent data. The app stays
  /// closed (fail closed) until storage can be read again.
  final bool storageFailure;
  final AppLockSettings settings;
  final bool isLocked;
  final int failedAttempts;
  final DateTime? lockoutUntil;
  final BiometricStatus biometric;

  /// Incremented when the lock screen should (re)offer the biometric prompt.
  final int biometricPromptNonce;

  /// True when biometric unlock was switched off because the device biometric
  /// setup changed.
  final bool biometricDisabledByChange;

  /// True while protected content must not be reachable or visible.
  bool get gateClosed =>
      !initialized || storageFailure || (settings.enabled && isLocked);

  bool get biometricUsable =>
      settings.enabled && settings.biometricEnabled && biometric.usable;

  AppLockState copyWith({
    bool? initialized,
    bool? storageFailure,
    AppLockSettings? settings,
    bool? isLocked,
    int? failedAttempts,
    DateTime? lockoutUntil,
    bool clearLockout = false,
    BiometricStatus? biometric,
    int? biometricPromptNonce,
    bool? biometricDisabledByChange,
  }) {
    return AppLockState(
      initialized: initialized ?? this.initialized,
      storageFailure: storageFailure ?? this.storageFailure,
      settings: settings ?? this.settings,
      isLocked: isLocked ?? this.isLocked,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockoutUntil: clearLockout ? null : (lockoutUntil ?? this.lockoutUntil),
      biometric: biometric ?? this.biometric,
      biometricPromptNonce: biometricPromptNonce ?? this.biometricPromptNonce,
      biometricDisabledByChange:
          biometricDisabledByChange ?? this.biometricDisabledByChange,
    );
  }
}

enum PinCheckStatus { success, wrong, lockedOut, busy, error }

@immutable
class PinCheckResult {
  const PinCheckResult(
    this.status, {
    this.failedAttempts = 0,
    this.lockoutUntil,
  });

  final PinCheckStatus status;
  final int failedAttempts;
  final DateTime? lockoutUntil;

  bool get isSuccess => status == PinCheckStatus.success;
}

class PinPolicyException implements Exception {
  const PinPolicyException(this.message);
  final String message;

  @override
  String toString() => 'PinPolicyException: $message';
}

/// Returns a user-facing problem with [pin], or null if it is acceptable.
String? validateNewPin(String pin) {
  if (pin.length != kPinLength || !RegExp(r'^\d+$').hasMatch(pin)) {
    return 'Your PIN must be $kPinLength digits.';
  }
  if (RegExp(r'^(\d)\1+$').hasMatch(pin)) {
    return 'Choose a PIN that is not one repeated digit.';
  }
  final digits = pin.codeUnits;
  var ascending = true;
  var descending = true;
  for (var i = 1; i < digits.length; i++) {
    final diff = digits[i] - digits[i - 1];
    if (diff != 1) ascending = false;
    if (diff != -1) descending = false;
  }
  if (ascending || descending) {
    return 'Avoid simple sequences such as 123456.';
  }
  return null;
}

// ---------------------------------------------------------------------------
// Controller
// ---------------------------------------------------------------------------

class AppLockController extends Notifier<AppLockState> {
  AppLockRepository get _repo => ref.read(appLockRepositoryProvider);
  BiometricAuthenticator get _biometrics =>
      ref.read(biometricAuthenticatorProvider);
  DateTime _now() => ref.read(clockProvider)();

  DateTime? _backgroundedAt;
  bool _wasBackgrounded = false;
  bool _backgroundedDuringExternalFlow = false;
  int _externalFlowDepth = 0;
  bool _authInProgress = false;
  bool _verifying = false;

  /// Fail closed until [initialize] completes.
  @override
  AppLockState build() => const AppLockState();

  // -- Startup --------------------------------------------------------------

  /// Await this before `runApp` so the first frame is already gated.
  Future<void> initialize() async {
    try {
      if (await ref.read(installMarkerProvider).consumeFreshInstall()) {
        await _repo.clearAll();
      }
      final loaded = await _repo.loadSettings();
      final pin = await _repo.loadPinRecord();
      if (loaded.enabled && pin == null) {
        throw const FormatException('Inconsistent lock state');
      }
      final attempts = await _repo.loadAttempts();
      final status = await _biometrics.status();
      final reconciled = _reconcileBiometric(loaded, status);
      if (reconciled.changed) await _repo.saveSettings(reconciled.settings);

      _emit(
        AppLockState(
          initialized: true,
          settings: reconciled.settings,
          // A cold start always begins locked when the lock is enabled.
          isLocked: reconciled.settings.enabled,
          failedAttempts: attempts.failedAttempts,
          lockoutUntil: _lockoutUntil(attempts),
          biometric: status,
          biometricDisabledByChange: reconciled.changed,
        ),
      );
    } on Object {
      // Never log the error: it may carry storage details.
      _emit(const AppLockState(initialized: true, storageFailure: true));
    }
  }

  Future<void> retryInitialize() => initialize();

  // -- PIN lifecycle ----------------------------------------------------------

  /// Creates a PIN and turns the lock on. Throws [PinPolicyException].
  Future<void> setupPin(String pin) async {
    if (state.settings.enabled) {
      throw StateError('App lock is already enabled.');
    }
    final problem = validateNewPin(pin);
    if (problem != null) throw PinPolicyException(problem);

    final record = await _buildRecord(pin);
    await _repo.savePinRecord(record);
    try {
      final settings = state.settings.copyWith(enabled: true);
      await _repo.saveSettings(settings);
      await _repo.saveAttempts(AttemptState.none);
      _emit(
        state.copyWith(
          settings: settings,
          isLocked: false,
          failedAttempts: 0,
          clearLockout: true,
        ),
      );
    } on Object {
      await _repo.deletePinRecord();
      rethrow;
    }
  }

  /// Verifies [pin] against the stored PBKDF2 record.
  ///
  /// The attempt is persisted BEFORE the derivation, so killing the app mid
  /// check cannot be used to get free guesses. On success the counter resets.
  Future<PinCheckResult> verifyPin(String pin, {bool unlock = true}) async {
    if (_verifying) return const PinCheckResult(PinCheckStatus.busy);
    _verifying = true;
    try {
      final until = state.lockoutUntil;
      if (until != null && _now().isBefore(until)) {
        return PinCheckResult(
          PinCheckStatus.lockedOut,
          failedAttempts: state.failedAttempts,
          lockoutUntil: until,
        );
      }

      final record = await _repo.loadPinRecord();
      if (record == null) return const PinCheckResult(PinCheckStatus.error);

      final pending = state.failedAttempts + 1;
      final penalty = lockoutFor(pending);
      final startedAt = _now();
      await _repo.saveAttempts(
        AttemptState(
          failedAttempts: pending,
          lockoutStartedAtMs:
              penalty == Duration.zero ? 0 : startedAt.millisecondsSinceEpoch,
          lockoutDurationMs: penalty.inMilliseconds,
        ),
      );

      final hasher = ref.read(pinHasherProvider);
      final derived = await hasher.derive(
        pin,
        record.salt,
        iterations: record.iterations,
      );

      if (PinHasher.constantTimeEquals(derived, record.hash)) {
        await _repo.saveAttempts(AttemptState.none);
        if (record.iterations < hasher.iterations) {
          await _repo.savePinRecord(await _buildRecord(pin));
        }
        _emit(
          state.copyWith(
            failedAttempts: 0,
            clearLockout: true,
            isLocked: unlock ? false : state.isLocked,
          ),
        );
        return const PinCheckResult(PinCheckStatus.success);
      }

      final nextUntil = penalty == Duration.zero ? null : startedAt.add(penalty);
      _emit(
        state.copyWith(
          failedAttempts: pending,
          lockoutUntil: nextUntil,
          clearLockout: nextUntil == null,
        ),
      );
      return PinCheckResult(
        nextUntil == null ? PinCheckStatus.wrong : PinCheckStatus.lockedOut,
        failedAttempts: pending,
        lockoutUntil: nextUntil,
      );
    } on Object {
      return const PinCheckResult(PinCheckStatus.error);
    } finally {
      _verifying = false;
    }
  }

  /// Safe PIN change: the current PIN is verified first (and counts toward the
  /// attempt limit), then the new record is written in a single operation, so
  /// a failure can never leave the app without a valid PIN.
  Future<PinCheckResult> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    final problem = validateNewPin(newPin);
    if (problem != null) throw PinPolicyException(problem);

    final check = await verifyPin(currentPin, unlock: false);
    if (!check.isSuccess) return check;
    try {
      await _repo.savePinRecord(await _buildRecord(newPin));
      return const PinCheckResult(PinCheckStatus.success);
    } on Object {
      return const PinCheckResult(PinCheckStatus.error);
    }
  }

  /// Turns the lock off after verifying the PIN, and removes all lock data.
  Future<PinCheckResult> disableLock(String pin) async {
    final check = await verifyPin(pin, unlock: false);
    if (!check.isSuccess) return check;
    try {
      await _repo.clearAll();
      _emit(
        state.copyWith(
          settings: const AppLockSettings(),
          isLocked: false,
          failedAttempts: 0,
          clearLockout: true,
          biometricDisabledByChange: false,
        ),
      );
      return const PinCheckResult(PinCheckStatus.success);
    } on Object {
      return const PinCheckResult(PinCheckStatus.error);
    }
  }

  // -- Manual lock, delay and biometrics --------------------------------------

  void lockNow() => _lock();

  Future<void> setAutoLockDelay(AutoLockDelay delay) async {
    if (!state.settings.enabled) return;
    final settings = state.settings.copyWith(autoLockDelay: delay);
    await _repo.saveSettings(settings);
    _emit(state.copyWith(settings: settings));
  }

  /// Turns biometric unlock on. Requires an existing PIN and a successful
  /// biometric prompt, so the user proves it works before relying on it.
  Future<BiometricResult> enableBiometrics() async {
    if (!state.settings.enabled) {
      return const BiometricResult(
        BiometricOutcome.unavailable,
        'Create a PIN before turning on biometric unlock.',
      );
    }
    if (_authInProgress) {
      return const BiometricResult(BiometricOutcome.failed);
    }
    final status = await _biometrics.status();
    if (!status.usable) {
      _emit(state.copyWith(biometric: status));
      return BiometricResult(
        BiometricOutcome.unavailable,
        status.supported
            ? 'No fingerprint or face is enrolled on this device. Add one in '
                'the device settings first.'
            : 'This device does not support biometric authentication.',
      );
    }
    _authInProgress = true;
    try {
      final result = await _biometrics.authenticate(
        reason: 'Confirm to turn on biometric unlock for Canvokeep',
      );
      if (result.isSuccess) {
        final settings = state.settings.copyWith(
          biometricEnabled: true,
          biometricSignature: status.signature,
        );
        await _repo.saveSettings(settings);
        _emit(
          state.copyWith(
            settings: settings,
            biometric: status,
            biometricDisabledByChange: false,
          ),
        );
      }
      return result;
    } finally {
      _authInProgress = false;
    }
  }

  Future<void> disableBiometrics() async {
    final settings = state.settings.copyWith(
      biometricEnabled: false,
      clearBiometricSignature: true,
    );
    await _repo.saveSettings(settings);
    _emit(state.copyWith(settings: settings, biometricDisabledByChange: false));
  }

  /// Attempts biometric unlock. On any failure the PIN pad remains available.
  Future<BiometricResult> unlockWithBiometrics() async {
    if (!state.isLocked || !state.biometricUsable || _authInProgress) {
      return const BiometricResult(BiometricOutcome.unavailable);
    }
    _authInProgress = true;
    try {
      // Re-check enrolment first: if the device biometric set changed, stop
      // trusting biometrics until the user re-confirms with their PIN.
      final status = await _biometrics.status();
      final reconciled = _reconcileBiometric(state.settings, status);
      if (reconciled.changed) {
        await _repo.saveSettings(reconciled.settings);
        _emit(
          state.copyWith(
            settings: reconciled.settings,
            biometric: status,
            biometricDisabledByChange: true,
          ),
        );
        return const BiometricResult(
          BiometricOutcome.unavailable,
          'Your device biometrics changed. Unlock with your PIN, then turn '
          'biometric unlock on again in Settings.',
        );
      }
      final result = await _biometrics.authenticate(reason: 'Unlock Canvokeep');
      if (result.isSuccess) _emit(state.copyWith(isLocked: false));
      return result;
    } finally {
      _authInProgress = false;
    }
  }

  /// Re-reads device biometric status (call when the settings screen opens).
  Future<void> refreshBiometricStatus() async {
    final status = await _biometrics.status();
    final reconciled = _reconcileBiometric(state.settings, status);
    if (reconciled.changed) await _repo.saveSettings(reconciled.settings);
    _emit(
      state.copyWith(
        biometric: status,
        settings: reconciled.settings,
        biometricDisabledByChange:
            reconciled.changed ? true : state.biometricDisabledByChange,
      ),
    );
  }

  void dismissBiometricNotice() {
    if (state.biometricDisabledByChange) {
      _emit(state.copyWith(biometricDisabledByChange: false));
    }
  }

  // -- Lifecycle ----------------------------------------------------------------

  /// Runs [action] (for example a system file picker or permission request)
  /// without treating the resulting background transition as the user leaving.
  /// A grace period of [kExternalFlowGrace] still applies, so the app cannot
  /// stay unlocked indefinitely.
  Future<T> runExternalFlow<T>(Future<T> Function() action) async {
    _externalFlowDepth++;
    try {
      return await action();
    } finally {
      _externalFlowDepth--;
    }
  }

  /// Single entry point for lifecycle changes. Called by exactly one observer,
  /// AppLockGate. Time is compared with wall-clock timestamps instead of
  /// timers, so it stays correct while the process is suspended.
  void handleLifecycle(AppLifecycleState lifecycle) {
    final current = state;
    if (!current.initialized ||
        current.storageFailure ||
        !current.settings.enabled) {
      return;
    }
    switch (lifecycle) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_authInProgress) return;
        if (!_wasBackgrounded) {
          _wasBackgrounded = true;
          _backgroundedAt = _now();
          _backgroundedDuringExternalFlow = _externalFlowDepth > 0;
        }
        if (!_backgroundedDuringExternalFlow &&
            current.settings.autoLockDelay == AutoLockDelay.immediately) {
          _lock();
        }
      case AppLifecycleState.resumed:
        if (_authInProgress || !_wasBackgrounded) return;
        final at = _backgroundedAt;
        final external = _backgroundedDuringExternalFlow;
        _wasBackgrounded = false;
        _backgroundedAt = null;
        _backgroundedDuringExternalFlow = false;

        if (!state.isLocked) {
          final delay = state.settings.autoLockDelay.duration;
          final threshold =
              external && delay < kExternalFlowGrace ? kExternalFlowGrace : delay;
          final elapsed = at == null ? threshold : _now().difference(at);
          // A negative duration means the clock was moved backwards: lock.
          if (elapsed.isNegative || elapsed >= threshold) _lock();
        }
        unawaited(_afterResume());
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _afterResume() async {
    if (state.settings.biometricEnabled) {
      try {
        await refreshBiometricStatus();
      } on Object {
        // Keep the current state; PIN remains available.
      }
    }
    if (state.isLocked && state.biometricUsable) {
      _emit(
        state.copyWith(biometricPromptNonce: state.biometricPromptNonce + 1),
      );
    }
  }

  // -- Internals ----------------------------------------------------------------

  void _lock() {
    final current = state;
    if (!current.initialized ||
        !current.settings.enabled ||
        current.isLocked ||
        current.storageFailure) {
      return;
    }
    _emit(current.copyWith(isLocked: true));
  }

  void _emit(AppLockState next) {
    final previous = state;
    state = next;
    if (previous.gateClosed != next.gateClosed ||
        previous.settings.enabled != next.settings.enabled ||
        previous.initialized != next.initialized ||
        previous.storageFailure != next.storageFailure) {
      unawaited(_syncPlatform());
    }
  }

  Future<void> _syncPlatform() async {
    final s = state;
    try {
      await ref.read(privacyPlatformProvider).configure(
            lockEnabled: !s.initialized || s.storageFailure || s.settings.enabled,
            locked: s.gateClosed,
          );
    } on Object {
      // Native hardening is best effort; Dart-side gating still applies.
    }
  }

  Future<PinRecord> _buildRecord(String pin) async {
    final hasher = ref.read(pinHasherProvider);
    final salt = hasher.generateSalt();
    final hash = await hasher.derive(pin, salt);
    return PinRecord(iterations: hasher.iterations, salt: salt, hash: hash);
  }

  ({AppLockSettings settings, bool changed}) _reconcileBiometric(
    AppLockSettings settings,
    BiometricStatus status,
  ) {
    if (!settings.biometricEnabled) return (settings: settings, changed: false);
    final stillValid =
        status.usable && status.signature == settings.biometricSignature;
    if (stillValid) return (settings: settings, changed: false);
    return (
      settings: settings.copyWith(
        biometricEnabled: false,
        clearBiometricSignature: true,
      ),
      changed: true,
    );
  }

  DateTime? _lockoutUntil(AttemptState attempts) {
    if (attempts.lockoutDurationMs <= 0) return null;
    final now = _now();
    final duration = Duration(milliseconds: attempts.lockoutDurationMs);
    final started =
        DateTime.fromMillisecondsSinceEpoch(attempts.lockoutStartedAtMs);
    // Clock moved backwards since the lockout began: restart the full penalty.
    if (now.isBefore(started)) return now.add(duration);
    final until = started.add(duration);
    return until.isAfter(now) ? until : null;
  }

  /// Escalating delay after repeated wrong PINs. The first four are free.
  @visibleForTesting
  static Duration lockoutFor(int failedAttempts) {
    if (failedAttempts < 5) return Duration.zero;
    switch (failedAttempts) {
      case 5:
        return const Duration(seconds: 30);
      case 6:
        return const Duration(minutes: 1);
      case 7:
        return const Duration(minutes: 5);
      case 8:
        return const Duration(minutes: 15);
      case 9:
        return const Duration(minutes: 30);
      default:
        return const Duration(hours: 1);
    }
  }
}
