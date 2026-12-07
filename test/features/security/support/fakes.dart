// NOTE: 'onmatics' below must match the `name:` in your pubspec.yaml.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_archive/features/security/application/app_lock_controller.dart';
import 'package:chat_archive/features/security/data/pin_hasher.dart';
import 'package:chat_archive/features/security/data/secure_kv_store.dart';
import 'package:chat_archive/features/security/domain/app_lock_models.dart';
import 'package:chat_archive/features/security/services/biometric_authenticator.dart';
import 'package:chat_archive/features/security/services/install_marker.dart';
import 'package:chat_archive/features/security/services/privacy_platform.dart';

/// Valid PIN used across tests (not a sequence, not repeated).
const String kTestPin = '482915';

class InMemorySecureKvStore implements SecureKeyValueStore {
  final Map<String, String> data = <String, String>{};
  bool failReads = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw PlatformException(code: 'read_failed');
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class FakeBiometricAuthenticator implements BiometricAuthenticator {
  FakeBiometricAuthenticator(this.currentStatus);

  BiometricStatus currentStatus;
  BiometricResult nextResult = const BiometricResult(BiometricOutcome.success);
  int authenticateCalls = 0;

  @override
  Future<BiometricStatus> status() async => currentStatus;

  @override
  Future<BiometricResult> authenticate({required String reason}) async {
    authenticateCalls++;
    return nextResult;
  }
}

class PrivacyCall {
  const PrivacyCall(this.lockEnabled, this.locked);
  final bool lockEnabled;
  final bool locked;
}

class FakePrivacyPlatform implements PrivacyPlatform {
  final List<PrivacyCall> configureCalls = <PrivacyCall>[];
  final List<String> excluded = <String>[];

  @override
  Future<void> configure({
    required bool lockEnabled,
    required bool locked,
  }) async {
    configureCalls.add(PrivacyCall(lockEnabled, locked));
  }

  @override
  Future<void> excludeFromBackup(String path) async => excluded.add(path);
}

class FakeInstallMarker implements InstallMarker {
  FakeInstallMarker(this.fresh);
  bool fresh;

  @override
  Future<bool> consumeFreshInstall() async {
    final value = fresh;
    fresh = false;
    return value;
  }
}

class TestClock {
  TestClock(this.now);
  DateTime now;

  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

/// Wires a ProviderContainer with fakes. Low PBKDF2 iterations keep tests fast.
class Harness {
  Harness({
    InMemorySecureKvStore? store,
    TestClock? clock,
    BiometricStatus biometric = BiometricStatus.none,
    bool freshInstall = false,
  })  : store = store ?? InMemorySecureKvStore(),
        clock = clock ?? TestClock(DateTime.utc(2026, 11, 29, 12)),
        biometrics = FakeBiometricAuthenticator(biometric),
        privacy = FakePrivacyPlatform(),
        marker = FakeInstallMarker(freshInstall) {
    container = ProviderContainer(
      overrides: [
        secureStoreProvider.overrideWithValue(this.store),
        clockProvider.overrideWithValue(this.clock.call),
        pinHasherProvider.overrideWithValue(const PinHasher(iterations: 1000)),
        biometricAuthenticatorProvider.overrideWithValue(biometrics),
        privacyPlatformProvider.overrideWithValue(privacy),
        installMarkerProvider.overrideWithValue(marker),
      ],
    );
  }

  final InMemorySecureKvStore store;
  final TestClock clock;
  final FakeBiometricAuthenticator biometrics;
  final FakePrivacyPlatform privacy;
  final FakeInstallMarker marker;
  late final ProviderContainer container;
  bool _disposed = false;

  AppLockController get controller =>
      container.read(appLockControllerProvider.notifier);
  AppLockState get state => container.read(appLockControllerProvider);

  Future<void> init() => controller.initialize();

  /// Initialise and create a PIN (lock enabled and currently unlocked).
  Future<void> enableWithPin([String pin = kTestPin]) async {
    await init();
    await controller.setupPin(pin);
  }

  /// Simulates a process restart: new container, same storage and clock.
  Harness restart({BiometricStatus? biometric}) {
    dispose();
    return Harness(
      store: store,
      clock: clock,
      biometric: biometric ?? biometrics.currentStatus,
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    container.dispose();
  }
}

const BiometricStatus kFingerprint = BiometricStatus(
  supported: true,
  enrolled: true,
  types: <String>['fingerprint'],
);

const BiometricStatus kFingerprintAndFace = BiometricStatus(
  supported: true,
  enrolled: true,
  types: <String>['fingerprint', 'face'],
);
