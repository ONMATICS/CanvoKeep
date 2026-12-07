import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/app_lock_controller.dart';
import '../domain/app_lock_models.dart';
import 'pin_pad.dart';

enum PinFlowMode {
  create,
  change,
  disable;

  static PinFlowMode parse(String? name) {
    for (final mode in values) {
      if (mode.name == name) return mode;
    }
    return PinFlowMode.create;
  }
}

enum _Step { current, enter, confirm }

/// One screen for the three PIN flows. Pops with `true` on success.
///
/// * create:  new PIN, confirm
/// * change:  current PIN, new PIN, confirm
/// * disable: current PIN
///
/// PINs live only in this State object for the duration of the flow and are
/// cleared as soon as the flow ends. They are never logged or put in routes.
class PinFlowScreen extends ConsumerStatefulWidget {
  const PinFlowScreen({super.key, required this.mode});

  final PinFlowMode mode;

  @override
  ConsumerState<PinFlowScreen> createState() => _PinFlowScreenState();
}

class _PinFlowScreenState extends ConsumerState<PinFlowScreen> {
  late _Step _step;
  String _pin = '';
  String? _currentPin;
  String? _firstPin;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _step = widget.mode == PinFlowMode.create ? _Step.enter : _Step.current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final enabled = ref.read(appLockControllerProvider).settings.enabled;
      final invalid = widget.mode == PinFlowMode.create ? enabled : !enabled;
      if (invalid) context.pop(false);
    });
  }

  @override
  void dispose() {
    _pin = '';
    _currentPin = null;
    _firstPin = null;
    super.dispose();
  }

  String get _title {
    switch (widget.mode) {
      case PinFlowMode.create:
        return 'Create PIN';
      case PinFlowMode.change:
        return 'Change PIN';
      case PinFlowMode.disable:
        return 'Turn off app lock';
    }
  }

  String get _prompt {
    switch (_step) {
      case _Step.current:
        return 'Enter your current PIN';
      case _Step.enter:
        return widget.mode == PinFlowMode.change
            ? 'Enter a new $kPinLength-digit PIN'
            : 'Choose a $kPinLength-digit PIN';
      case _Step.confirm:
        return 'Re-enter the PIN to confirm';
    }
  }

  void _onDigit(String digit) {
    if (_busy || _pin.length >= kPinLength) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += digit;
      _message = null;
    });
    if (_pin.length == kPinLength) unawaited(_complete());
  }

  void _onBackspace() {
    if (_busy || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _complete() async {
    final entered = _pin;
    final controller = ref.read(appLockControllerProvider.notifier);
    setState(() => _busy = true);

    String? error;
    var nextStep = _step;
    var finished = false;

    try {
      switch (_step) {
        case _Step.current:
          if (widget.mode == PinFlowMode.disable) {
            final result = await controller.disableLock(entered);
            if (result.isSuccess) {
              finished = true;
            } else {
              error = _describe(result);
            }
          } else {
            final result = await controller.verifyPin(entered, unlock: false);
            if (result.isSuccess) {
              _currentPin = entered;
              nextStep = _Step.enter;
            } else {
              error = _describe(result);
            }
          }
        case _Step.enter:
          final problem = validateNewPin(entered);
          if (problem != null) {
            error = problem;
          } else {
            _firstPin = entered;
            nextStep = _Step.confirm;
          }
        case _Step.confirm:
          if (entered != _firstPin) {
            error = 'The PINs did not match. Choose your PIN again.';
            _firstPin = null;
            nextStep = _Step.enter;
          } else if (widget.mode == PinFlowMode.change) {
            final result = await controller.changePin(
              currentPin: _currentPin ?? '',
              newPin: entered,
            );
            if (result.isSuccess) {
              finished = true;
            } else {
              error = _describe(result);
            }
          } else {
            await controller.setupPin(entered);
            finished = true;
          }
      }
    } on PinPolicyException catch (e) {
      error = e.message;
      nextStep = _Step.enter;
    } on Object {
      error = 'Something went wrong. Please try again.';
    }

    if (!mounted) return;
    if (finished) {
      _currentPin = null;
      _firstPin = null;
      context.pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _pin = '';
      _step = nextStep;
      _message = error;
    });
    if (error != null) HapticFeedback.heavyImpact();
  }

  String _describe(PinCheckResult result) {
    switch (result.status) {
      case PinCheckStatus.wrong:
        return 'Incorrect PIN.';
      case PinCheckStatus.lockedOut:
        final until = result.lockoutUntil;
        if (until == null) return 'Too many incorrect attempts. Try again later.';
        final remaining = until.difference(ref.read(clockProvider)());
        final minutes = (remaining.inSeconds / 60).ceil().clamp(1, 600);
        return 'Too many incorrect attempts. Try again in about '
            '$minutes ${minutes == 1 ? 'minute' : 'minutes'}.';
      case PinCheckStatus.busy:
      case PinCheckStatus.error:
        return 'Could not check the PIN. Please try again.';
      case PinCheckStatus.success:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const SizedBox(height: 16),
                  Text(_prompt, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 28),
                  PinDots(filled: _pin.length, hasError: _message != null),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 44,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _message ?? '',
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
                    enabled: !_busy,
                    onDigit: _onDigit,
                    onBackspace: _onBackspace,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
