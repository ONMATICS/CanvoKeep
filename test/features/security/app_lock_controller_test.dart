import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/features/security/application/app_lock_controller.dart';
import 'package:chat_archive/features/security/data/app_lock_repository.dart';
import 'package:chat_archive/features/security/domain/app_lock_models.dart';
import 'package:chat_archive/features/security/services/biometric_authenticator.dart';

import 'support/fakes.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  group('PIN creation and secure storage', () {
    test('creates a PIN, enables the lock and stays unlocked', () async {
      await h.enableWithPin();
      expect(h.state.settings.enabled, isTrue);
      expect(h.state.isLocked, isFalse);
      expect(h.state.gateClosed, isFalse);
    });

    test('never stores the PIN in plain text', () async {
      await h.enableWithPin();
      for (final value in h.store.data.values) {
        expect(value.contains(kTestPin), isFalse);
      }
      final record = jsonDecode(h.store.data[AppLockRepository.pinKey]!)
          as Map<String, dynamic>;
      expect(record['kdf'], 'pbkdf2-hmac-sha256');
      expect(base64Decode(record['salt'] as String).length, 16);
      expect(base64Decode(record['hash'] as String).length, 32);
      expect(record.containsKey('pin'), isFalse);
    });

    test('uses a fresh random salt for every PIN', () async {
      await h.enableWithPin();
      final first = h.store.data[AppLockRepository.pinKey];
      final other = Harness();
      await other.enableWithPin();
      expect(other.store.data[AppLockRepository.pinKey], isNot(first));
      other.dispose();
    });

    test('rejects weak or malformed PINs', () async {
      await h.init();
      for (final pin in ['000000', '123456', '654321', '12345', '12ab56']) {
        expect(
          () => h.controller.setupPin(pin),
          throwsA(isA<PinPolicyException>()),
          reason: pin,
        );
      }
      expect(h.state.settings.enabled, isFalse);
    });

    test('PinRecord never prints its contents', () async {
      await h.enableWithPin();
      final record = await AppLockRepository(h.store).loadPinRecord();
      expect(record.toString(), 'PinRecord(<redacted>)');
    });
  });

  group('PIN verification and attempt limiting', () {
    test('cold start is locked; correct PIN unlocks', () async {
      await h.enableWithPin();
      final next = h.restart();
      await next.init();
      expect(next.state.isLocked, isTrue);
      expect(next.state.gateClosed, isTrue);

      final result = await next.controller.verifyPin(kTestPin);
      expect(result.status, PinCheckStatus.success);
      expect(next.state.gateClosed, isFalse);
      next.dispose();
    });

    test('wrong PIN keeps the gate closed and counts attempts', () async {
      await h.enableWithPin();
      h.controller.lockNow();
      final result = await h.controller.verifyPin('111112');
      expect(result.status, PinCheckStatus.wrong);
      expect(h.state.failedAttempts, 1);
      expect(h.state.gateClosed, isTrue);
    });

    test('five wrong PINs trigger a 30 s lockout, even for the right PIN',
        () async {
      await h.enableWithPin();
      h.controller.lockNow();
      PinCheckResult? last;
      for (var i = 0; i < 5; i++) {
        last = await h.controller.verifyPin('111112');
      }
      expect(last!.status, PinCheckStatus.lockedOut);
      expect(
        h.state.lockoutUntil,
        h.clock.now.add(const Duration(seconds: 30)),
      );

      final blocked = await h.controller.verifyPin(kTestPin);
      expect(blocked.status, PinCheckStatus.lockedOut);
      expect(h.state.gateClosed, isTrue);

      h.clock.advance(const Duration(seconds: 31));
      final ok = await h.controller.verifyPin(kTestPin);
      expect(ok.status, PinCheckStatus.success);
      expect(h.state.failedAttempts, 0);
    });

    test('delays escalate with further failures', () {
      expect(AppLockController.lockoutFor(4), Duration.zero);
      expect(AppLockController.lockoutFor(5), const Duration(seconds: 30));
      expect(AppLockController.lockoutFor(6), const Duration(minutes: 1));
      expect(AppLockController.lockoutFor(7), const Duration(minutes: 5));
      expect(AppLockController.lockoutFor(8), const Duration(minutes: 15));
      expect(AppLockController.lockoutFor(9), const Duration(minutes: 30));
      expect(AppLockController.lockoutFor(25), const Duration(hours: 1));
    });

    test('attempts and lockout survive a restart', () async {
      await h.enableWithPin();
      h.controller.lockNow();
      for (var i = 0; i < 5; i++) {
        await h.controller.verifyPin('111112');
      }
      final next = h.restart();
      await next.init();
      expect(next.state.failedAttempts, 5);
      expect(next.state.lockoutUntil, isNotNull);
      final blocked = await next.controller.verifyPin(kTestPin);
      expect(blocked.status, PinCheckStatus.lockedOut);
      next.dispose();
    });

    test('moving the clock backwards does not shorten a lockout', () async {
      await h.enableWithPin();
      h.controller.lockNow();
      for (var i = 0; i < 5; i++) {
        await h.controller.verifyPin('111112');
      }
      h.clock.advance(const Duration(hours: -2));
      final next = h.restart();
      await next.init();
      expect(next.state.lockoutUntil, isNotNull);
      next.dispose();
    });
  });

  group('PIN change and removal', () {
    test('wrong current PIN does not change anything', () async {
      await h.enableWithPin();
      final before = h.store.data[AppLockRepository.pinKey];
      final result = await h.controller.changePin(
        currentPin: '111112',
        newPin: '739104',
      );
      expect(result.status, PinCheckStatus.wrong);
      expect(h.store.data[AppLockRepository.pinKey], before);
    });

    test('correct current PIN replaces the record with a new salt', () async {
      await h.enableWithPin();
      final before = h.store.data[AppLockRepository.pinKey];
      final result = await h.controller.changePin(
        currentPin: kTestPin,
        newPin: '739104',
      );
      expect(result.isSuccess, isTrue);
      expect(h.store.data[AppLockRepository.pinKey], isNot(before));

      expect((await h.controller.verifyPin(kTestPin)).isSuccess, isFalse);
      expect((await h.controller.verifyPin('739104')).isSuccess, isTrue);
    });

    test('weak new PIN is rejected before anything is verified', () async {
      await h.enableWithPin();
      expect(
        () => h.controller.changePin(currentPin: kTestPin, newPin: '111111'),
        throwsA(isA<PinPolicyException>()),
      );
    });

    test('disabling requires the PIN and removes all lock data', () async {
      await h.enableWithPin();
      expect((await h.controller.disableLock('111112')).isSuccess, isFalse);
      expect(h.state.settings.enabled, isTrue);

      expect((await h.controller.disableLock(kTestPin)).isSuccess, isTrue);
      expect(h.state.settings.enabled, isFalse);
      expect(h.state.gateClosed, isFalse);
      expect(h.store.data, isEmpty);
    });
  });

  group('Storage behaviour', () {
    test('unreadable storage fails closed', () async {
      h.store.failReads = true;
      await h.init();
      expect(h.state.storageFailure, isTrue);
      expect(h.state.gateClosed, isTrue);
    });

    test('corrupt PIN record fails closed', () async {
      await h.enableWithPin();
      h.store.data[AppLockRepository.pinKey] = 'not json';
      final next = h.restart();
      await next.init();
      expect(next.state.gateClosed, isTrue);
      expect(next.state.storageFailure, isTrue);
      next.dispose();
    });

    test('lock enabled without a PIN record fails closed', () async {
      await h.enableWithPin();
      h.store.data.remove(AppLockRepository.pinKey);
      final next = h.restart();
      await next.init();
      expect(next.state.storageFailure, isTrue);
      next.dispose();
    });

    test('stale Keychain data from a previous install is cleared', () async {
      await h.enableWithPin();
      final reinstalled = Harness(store: h.store, freshInstall: true);
      await reinstalled.init();
      expect(reinstalled.state.settings.enabled, isFalse);
      expect(reinstalled.state.gateClosed, isFalse);
      expect(h.store.data, isEmpty);
      reinstalled.dispose();
    });

    test('native privacy layer is told when the gate opens and closes',
        () async {
      await h.init();
      expect(h.privacy.configureCalls.last.lockEnabled, isFalse);
      await h.controller.setupPin(kTestPin);
      await pumpEventQueue();
      expect(h.privacy.configureCalls.last.lockEnabled, isTrue);
      expect(h.privacy.configureCalls.last.locked, isFalse);
      h.controller.lockNow();
      await pumpEventQueue();
      expect(h.privacy.configureCalls.last.locked, isTrue);
    });
  });

  group('Settings persistence', () {
    test('delay and biometric choices survive a restart', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.setAutoLockDelay(AutoLockDelay.minute1);
      expect((await bio.controller.enableBiometrics()).isSuccess, isTrue);

      final next = bio.restart();
      await next.init();
      expect(next.state.settings.autoLockDelay, AutoLockDelay.minute1);
      expect(next.state.settings.biometricEnabled, isTrue);
      expect(next.state.settings.enabled, isTrue);
      next.dispose();
    });
  });

  group('Biometrics', () {
    test('cannot be enabled before a PIN exists', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.init();
      final result = await bio.controller.enableBiometrics();
      expect(result.outcome, BiometricOutcome.unavailable);
      expect(bio.state.settings.biometricEnabled, isFalse);
      bio.dispose();
    });

    test('unavailable on devices without enrolled biometrics', () async {
      await h.enableWithPin();
      final result = await h.controller.enableBiometrics();
      expect(result.outcome, BiometricOutcome.unavailable);
      expect(h.state.settings.biometricEnabled, isFalse);
      expect(h.biometrics.authenticateCalls, 0);
    });

    test('enabling requires a successful biometric prompt', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      bio.biometrics.nextResult = const BiometricResult(
        BiometricOutcome.cancelled,
      );
      await bio.controller.enableBiometrics();
      expect(bio.state.settings.biometricEnabled, isFalse);

      bio.biometrics.nextResult = const BiometricResult(
        BiometricOutcome.success,
      );
      await bio.controller.enableBiometrics();
      expect(bio.state.settings.biometricEnabled, isTrue);
      bio.dispose();
    });

    test('biometric success unlocks', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();
      bio.controller.lockNow();
      final result = await bio.controller.unlockWithBiometrics();
      expect(result.isSuccess, isTrue);
      expect(bio.state.gateClosed, isFalse);
      bio.dispose();
    });

    test('biometric failure leaves the PIN fallback working', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();
      bio.controller.lockNow();

      bio.biometrics.nextResult = const BiometricResult(
        BiometricOutcome.failed,
        'Biometric authentication failed.',
      );
      final failed = await bio.controller.unlockWithBiometrics();
      expect(failed.outcome, BiometricOutcome.failed);
      expect(bio.state.gateClosed, isTrue);

      final pin = await bio.controller.verifyPin(kTestPin);
      expect(pin.isSuccess, isTrue);
      expect(bio.state.gateClosed, isFalse);
      bio.dispose();
    });

    test('biometric unlock is refused while the app is unlocked', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();
      final result = await bio.controller.unlockWithBiometrics();
      expect(result.outcome, BiometricOutcome.unavailable);
      bio.dispose();
    });

    test('enrolment change at startup disables biometrics safely', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();

      final next = bio.restart(biometric: kFingerprintAndFace);
      await next.init();
      expect(next.state.settings.biometricEnabled, isFalse);
      expect(next.state.biometricDisabledByChange, isTrue);
      expect(next.state.settings.enabled, isTrue); // PIN lock is unaffected
      next.dispose();
    });

    test('enrolment change while locked refuses the prompt', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();
      bio.controller.lockNow();

      bio.biometrics.currentStatus = BiometricStatus.none;
      final result = await bio.controller.unlockWithBiometrics();
      expect(result.outcome, BiometricOutcome.unavailable);
      expect(bio.biometrics.authenticateCalls, 1); // only the enable prompt
      expect(bio.state.settings.biometricEnabled, isFalse);
      expect(bio.state.gateClosed, isTrue);
      bio.dispose();
    });

    test('maps platform error codes to clear messages', () {
      expect(
        LocalAuthBiometricAuthenticator.mapErrorCode('userCanceled').outcome,
        BiometricOutcome.cancelled,
      );
      expect(
        LocalAuthBiometricAuthenticator.mapErrorCode('biometricLockout')
            .outcome,
        BiometricOutcome.lockedOut,
      );
      expect(
        LocalAuthBiometricAuthenticator.mapErrorCode('noBiometricsEnrolled')
            .outcome,
        BiometricOutcome.unavailable,
      );
      expect(
        LocalAuthBiometricAuthenticator.mapErrorCode('somethingNew').message,
        contains('somethingNew'),
      );
    });
  });

  group('Lifecycle and automatic locking', () {
    test('manual lock closes the gate', () async {
      await h.enableWithPin();
      h.controller.lockNow();
      expect(h.state.gateClosed, isTrue);
    });

    test('immediate delay locks as soon as the app is hidden', () async {
      await h.enableWithPin();
      h.controller.handleLifecycle(AppLifecycleState.hidden);
      expect(h.state.gateClosed, isTrue);
    });

    test('inactive alone (system dialogs) does not lock', () async {
      await h.enableWithPin();
      h.controller.handleLifecycle(AppLifecycleState.inactive);
      h.controller.handleLifecycle(AppLifecycleState.resumed);
      expect(h.state.gateClosed, isFalse);
    });

    test('delayed lock: quick return stays unlocked', () async {
      await h.enableWithPin();
      await h.controller.setAutoLockDelay(AutoLockDelay.seconds30);
      h.controller.handleLifecycle(AppLifecycleState.hidden);
      h.controller.handleLifecycle(AppLifecycleState.paused);
      expect(h.state.gateClosed, isFalse);
      h.clock.advance(const Duration(seconds: 10));
      h.controller.handleLifecycle(AppLifecycleState.resumed);
      expect(h.state.gateClosed, isFalse);
    });

    test('delayed lock: returning after the delay locks', () async {
      await h.enableWithPin();
      await h.controller.setAutoLockDelay(AutoLockDelay.seconds30);
      h.controller.handleLifecycle(AppLifecycleState.hidden);
      h.clock.advance(const Duration(seconds: 31));
      h.controller.handleLifecycle(AppLifecycleState.resumed);
      expect(h.state.gateClosed, isTrue);
    });

    test('clock moved backwards while away locks the app', () async {
      await h.enableWithPin();
      await h.controller.setAutoLockDelay(AutoLockDelay.minutes5);
      h.controller.handleLifecycle(AppLifecycleState.hidden);
      h.clock.advance(const Duration(minutes: -10));
      h.controller.handleLifecycle(AppLifecycleState.resumed);
      expect(h.state.gateClosed, isTrue);
    });

    test('lifecycle is ignored when app lock is off', () async {
      await h.init();
      h.controller.handleLifecycle(AppLifecycleState.hidden);
      h.controller.handleLifecycle(AppLifecycleState.resumed);
      expect(h.state.gateClosed, isFalse);
    });

    test('system pickers started by the app do not trigger an instant lock',
        () async {
      await h.enableWithPin();
      await h.controller.runExternalFlow(() async {
        h.controller.handleLifecycle(AppLifecycleState.hidden);
        h.clock.advance(const Duration(seconds: 20));
        h.controller.handleLifecycle(AppLifecycleState.resumed);
      });
      expect(h.state.gateClosed, isFalse);
    });

    test('external-flow grace is bounded', () async {
      await h.enableWithPin();
      await h.controller.runExternalFlow(() async {
        h.controller.handleLifecycle(AppLifecycleState.hidden);
        h.clock.advance(kExternalFlowGrace + const Duration(seconds: 1));
        h.controller.handleLifecycle(AppLifecycleState.resumed);
      });
      expect(h.state.gateClosed, isTrue);
    });

    test('resuming while locked re-offers the biometric prompt', () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();
      final before = bio.state.biometricPromptNonce;

      bio.controller.handleLifecycle(AppLifecycleState.hidden); // locks
      bio.controller.handleLifecycle(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(bio.state.gateClosed, isTrue);
      expect(bio.state.biometricPromptNonce, greaterThan(before));
      bio.dispose();
    });

    test('a biometric prompt in progress does not cause a lock loop',
        () async {
      final bio = Harness(biometric: kFingerprint);
      await bio.enableWithPin();
      await bio.controller.enableBiometrics();
      bio.controller.lockNow();
      final before = bio.state.biometricPromptNonce;

      await bio.controller.unlockWithBiometrics();
      bio.controller.handleLifecycle(AppLifecycleState.inactive);
      bio.controller.handleLifecycle(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(bio.state.biometricPromptNonce, before);
      bio.dispose();
    });
  });
}
