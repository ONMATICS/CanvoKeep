import 'package:material_ui/material_ui.dart';

import '../domain/app_lock_models.dart';

/// Row of dots showing how many digits were entered. Never shows digits.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.filled, this.hasError = false});

  final int filled;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = hasError ? scheme.error : scheme.primary;
    return Semantics(
      label: '$filled of $kPinLength digits entered',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List<Widget>.generate(kPinLength, (index) {
            final isFilled = index < filled;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isFilled ? active : Colors.transparent,
                border: Border.all(
                  color: isFilled ? active : scheme.outline,
                  width: 1.5,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Numeric keypad. Keeps no state; the parent owns the entered digits.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.onBiometric,
    this.biometricIcon = Icons.fingerprint,
    this.enabled = true,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  /// When non-null a biometric key is shown at the bottom left.
  final VoidCallback? onBiometric;
  final IconData biometricIcon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    Widget digit(String value) => _PadKey(
          semanticLabel: value,
          onPressed: enabled ? () => onDigit(value) : null,
          child: Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        );

    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: keys,
          ),
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        row(<Widget>[digit('1'), digit('2'), digit('3')]),
        row(<Widget>[digit('4'), digit('5'), digit('6')]),
        row(<Widget>[digit('7'), digit('8'), digit('9')]),
        row(<Widget>[
          onBiometric == null
              ? const _PadKey.empty()
              : _PadKey(
                  semanticLabel: 'Unlock with biometrics',
                  onPressed: onBiometric,
                  child: Icon(biometricIcon, size: 28),
                ),
          digit('0'),
          _PadKey(
            semanticLabel: 'Delete last digit',
            onPressed: enabled ? onBackspace : null,
            child: const Icon(Icons.backspace_outlined),
          ),
        ]),
      ],
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({
    required this.child,
    required this.onPressed,
    required this.semanticLabel,
  });

  const _PadKey.empty()
      : child = null,
        onPressed = null,
        semanticLabel = '';

  final Widget? child;
  final VoidCallback? onPressed;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final scheme = Theme.of(context).colorScheme;
    if (child == null) {
      return const SizedBox(width: size + 16, height: size);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: ExcludeSemantics(
          child: Material(
            color: scheme.surfaceContainerHighest,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: size,
                height: size,
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
