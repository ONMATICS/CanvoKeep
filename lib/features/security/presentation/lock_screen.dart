import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/app_lock_controller.dart';
import '../domain/app_lock_models.dart';
import '../services/biometric_authenticator.dart';
import 'pin_pad.dart';

/// Full-screen lock UI. Drawn by AppLockGate above the Navigator, so it needs
/// no route and no Overlay (the PIN pad uses no text fields).
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String _pin = '';
  String? _message;
  bool _checking = false;
  bool _biometricBusy = false;
  Duration _remaining = Duration.zero;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncCountdown();
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
        unawaited(_promptBiometric());
      }
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    super.dispose();
  }

  // -- Countdown (UI only; the lockout itself is enforced by the controller) --

  void _syncCountdown() {
    _countdown?.cancel();
    final until = ref.read(appLockControllerProvider).lockoutUntil;
    final now = ref.read(clockProvider)();
    if (until == null || !now.isBefore(until)) {
      if (_remaining != Duration.zero) setState(() => _remaining = Duration.zero);
      return;
    }
    setState(() => _remaining = until.difference(now));
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      final tick = ref.read(clockProvider)();
      if (!mounted) {
        timer.cancel();
      } else if (!tick.isBefore(until)) {
        timer.cancel();
        setState(() {
          _remaining = Duration.zero;
          _message = null;
        });
      } else {
        setState(() => _remaining = until.difference(tick));
      }
    });
  }

  // -- Input ---------------------------------------------------------------

  void _onDigit(String digit) {
    if (_checking || _remaining > Duration.zero || _pin.length >= kPinLength) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _pin += digit;
      _message = null;
    });
    if (_pin.length == kPinLength) unawaited(_submit());
  }

  void _onBackspace() {
    if (_checking || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final entered = _pin;
    setState(() => _checking = true);
    final result =
        await ref.read(appLockControllerProvider.notifier).verifyPin(entered);
    if (!mounted) return; // Unlocked: the gate removed this screen.
    setState(() {
      _checking = false;
      _pin = '';
      _message = _messageFor(result);
    });
    if (!result.isSuccess) HapticFeedback.heavyImpact();
    _syncCountdown();
  }

  String? _messageFor(PinCheckResult result) {
    switch (result.status) {
      case PinCheckStatus.success:
        return null;
      case PinCheckStatus.wrong:
        final left = 5 - result.failedAttempts;
        return left > 0 && left <= 2
            ? 'Incorrect PIN. $left ${left == 1 ? 'attempt' : 'attempts'} left '
                'before a temporary lock.'
            : 'Incorrect PIN.';
      case PinCheckStatus.lockedOut:
        return 'Too many incorrect attempts.';
      case PinCheckStatus.busy:
        return null;
      case PinCheckStatus.error:
        return 'Could not check the PIN. Please try again.';
    }
  }

  Future<void> _promptBiometric() async {
    if (!mounted || _biometricBusy) return;
    final state = ref.read(appLockControllerProvider);
    if (!state.isLocked || !state.biometricUsable) return;
    _biometricBusy = true;
    final result =
        await ref.read(appLockControllerProvider.notifier).unlockWithBiometrics();
    _biometricBusy = false;
    if (!mounted) return;
    if (result.outcome != BiometricOutcome.success &&
        result.outcome != BiometricOutcome.cancelled &&
        result.message != null) {
      setState(() => _message = result.message);
    }
  }

  // -- UI --------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      appLockControllerProvider.select((s) => s.biometricPromptNonce),
      (previous, next) => unawaited(_promptBiometric()),
    );
    ref.listen<DateTime?>(
      appLockControllerProvider.select((s) => s.lockoutUntil),
      (previous, next) => _syncCountdown(),
    );

    final state = ref.watch(appLockControllerProvider);
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: state.storageFailure
            ? _StorageFailureView(
                onRetry: () =>
                    ref.read(appLockControllerProvider.notifier).retryInitialize(),
              )
            : LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: _buildBody(context, state),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppLockState state) {
    final theme = Theme.of(context);
    final lockedOut = _remaining > Duration.zero;
    final message = lockedOut
        ? 'Too many incorrect attempts. Try again in ${_format(_remaining)}.'
        : _message;
    final icon = defaultTargetPlatform == TargetPlatform.iOS &&
            state.biometric.hasFace
        ? Icons.face_unlock_outlined
        : Icons.fingerprint;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        const SizedBox(height: 24),
        Image.asset(
          'assets/branding/canvokeep_symbol.png',
          width: 56,
          height: 56,
        ),
        const SizedBox(height: 16),
        Text('Canvokeep is locked', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Enter your PIN to continue',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 28),
        PinDots(filled: _pin.length, hasError: message != null),
        const SizedBox(height: 16),
        SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Semantics(
              liveRegion: true,
              child: Text(
                message ?? '',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        PinPad(
          enabled: !_checking && !lockedOut,
          onDigit: _onDigit,
          onBackspace: _onBackspace,
          biometricIcon: icon,
          onBiometric: state.biometricUsable
              ? () => unawaited(_promptBiometric())
              : null,
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  static String _format(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}

class _StorageFailureView extends StatelessWidget {
  const _StorageFailureView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.lock_outline, size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'Secure storage is unavailable',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Canvokeep could not read its security settings, so your '
              'conversations stay locked. Restart your device and try again.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
