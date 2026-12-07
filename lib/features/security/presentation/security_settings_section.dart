import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/app_lock_controller.dart';
import '../application/app_lock_router.dart';
import '../domain/app_lock_models.dart';
import '../services/biometric_authenticator.dart';

/// Drop this into the existing Settings screen (inside its ListView/Column).
/// Rows are shown only when the feature is implemented and supported.
class SecuritySettingsSection extends ConsumerStatefulWidget {
  const SecuritySettingsSection({super.key});

  @override
  ConsumerState<SecuritySettingsSection> createState() =>
      _SecuritySettingsSectionState();
}

class _SecuritySettingsSectionState
    extends ConsumerState<SecuritySettingsSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref.read(appLockControllerProvider.notifier).refreshBiometricStatus(),
        );
      }
    });
  }

  AppLockController get _controller =>
      ref.read(appLockControllerProvider.notifier);

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleLock(bool turnOn) async {
    if (turnOn) {
      final created =
          await context.push<bool>('$kPinFlowRoutePath?mode=create');
      if (created != true || !mounted) return;
      final status = ref.read(appLockControllerProvider).biometric;
      if (status.usable) {
        final label = biometricLabel(status, defaultTargetPlatform);
        final enable = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Use $label?'),
            content: const Text(
              'Unlock Canvokeep with biometrics instead of typing your PIN. '
              'Your PIN always remains available as a fallback.',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Turn on'),
              ),
            ],
          ),
        );
        if (enable == true && mounted) await _enableBiometrics();
      }
    } else {
      final removed =
          await context.push<bool>('$kPinFlowRoutePath?mode=disable');
      if (removed == true && mounted) _snack('App lock turned off.');
    }
  }

  Future<void> _enableBiometrics() async {
    final result = await _controller.enableBiometrics();
    if (!mounted) return;
    if (!result.isSuccess &&
        result.outcome != BiometricOutcome.cancelled &&
        result.message != null) {
      _snack(result.message!);
    }
  }

  Future<void> _toggleBiometrics(bool turnOn) async {
    if (turnOn) {
      await _enableBiometrics();
    } else {
      await _controller.disableBiometrics();
    }
  }

  Future<void> _changePin() async {
    final changed = await context.push<bool>('$kPinFlowRoutePath?mode=change');
    if (changed == true && mounted) _snack('PIN changed.');
  }

  Future<void> _pickDelay(AutoLockDelay current) async {
    final picked = await showModalBottomSheet<AutoLockDelay>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const ListTile(
              title: Text('Lock the app'),
              subtitle: Text('After you leave Canvokeep'),
            ),
            for (final delay in AutoLockDelay.values)
              ListTile(
                title: Text(delay.label),
                trailing: delay == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(context).pop(delay),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await _controller.setAutoLockDelay(picked);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appLockControllerProvider);
    final enabled = state.settings.enabled;
    final label = biometricLabel(state.biometric, defaultTargetPlatform);
    final showBiometric =
        enabled && (state.biometric.usable || state.settings.biometricEnabled);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'Security & privacy',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.lock_outline),
          title: const Text('App lock'),
          subtitle: Text(
            enabled
                ? 'A PIN is required to open Canvokeep'
                : 'Require a PIN to open Canvokeep',
          ),
          value: enabled,
          onChanged: _toggleLock,
        ),
        if (enabled) ...<Widget>[
          ListTile(
            leading: const Icon(Icons.pin_outlined),
            title: const Text('Change PIN'),
            onTap: _changePin,
          ),
          if (showBiometric)
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: Text(label),
              subtitle: Text(
                state.biometricDisabledByChange
                    ? 'Turned off because this device\u2019s biometrics changed. '
                        'Turn it on again to re-confirm.'
                    : 'Unlock with biometrics. Your PIN stays available.',
              ),
              value: state.settings.biometricEnabled,
              onChanged: _toggleBiometrics,
            ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Automatic lock'),
            subtitle: Text(state.settings.autoLockDelay.label),
            onTap: () => _pickDelay(state.settings.autoLockDelay),
          ),
          ListTile(
            leading: const Icon(Icons.lock_clock_outlined),
            title: const Text('Lock now'),
            onTap: _controller.lockNow,
          ),
        ],
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Privacy information'),
          onTap: () => showPrivacyInfo(context),
        ),
      ],
    );
  }
}

/// Plain-language summary of what the lock does and does not do.
Future<void> showPrivacyInfo(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Privacy information'),
      scrollable: true,
      content: const Text(
        'Stays on your device\n'
        'Imported chats, media and search data are stored only in Canvokeep\u2019s '
        'private storage. There are no accounts, no cloud sync, no analytics, '
        'and the app does not request network access.\n\n'
        'What app lock does\n'
        'It stops other people from opening Canvokeep on an unlocked phone. '
        'Your PIN is never stored. Only a salted, slow hash of it is kept in '
        'the system secure storage (Android Keystore or iOS Keychain). '
        'Repeated wrong PINs trigger increasing delays.\n\n'
        'What it does not do\n'
        'App lock is not full database encryption. Your conversations are '
        'protected at rest by your device\u2019s own encryption and screen '
        'lock, so keep a strong device passcode. The original WhatsApp export '
        'ZIP stays wherever you saved it until you delete it yourself.\n\n'
        'Backups and screenshots\n'
        'Canvokeep data is excluded from Android and iCloud backups, so it will '
        'not be restored onto a new phone. On Android, screenshots and the '
        'recent-apps preview are blocked while the app is locked. On iOS, the '
        'app switcher shows a blank cover instead of your chats.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
