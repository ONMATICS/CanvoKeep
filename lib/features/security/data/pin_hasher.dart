import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// PBKDF2-HMAC-SHA256 with a unique random salt per PIN.
///
/// Derivation runs in a short-lived isolate so the UI thread never janks.
/// The PIN is never logged and never placed in an exception message.
class PinHasher {
  const PinHasher({this.iterations = defaultIterations});

  /// Tuned for pure-Dart execution on mid-range phones (well under 1 s).
  /// The value is stored in each record, so it can be raised later and old
  /// records are upgraded on the next successful unlock.
  static const int defaultIterations = 100000;
  static const int saltLength = 16;

  final int iterations;

  Uint8List generateSalt() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(saltLength, (_) => random.nextInt(256)),
    );
  }

  Future<Uint8List> derive(
    String pin,
    Uint8List salt, {
    int? iterations,
  }) {
    final rounds = iterations ?? this.iterations;
    return Isolate.run(() => _pbkdf2(pin, salt, rounds));
  }

  /// Constant-time comparison.
  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

Future<Uint8List> _pbkdf2(String pin, Uint8List salt, int iterations) async {
  final algorithm = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  final key = await algorithm.deriveKeyFromPassword(
    password: pin,
    nonce: salt,
  );
  return Uint8List.fromList(await key.extractBytes());
}
