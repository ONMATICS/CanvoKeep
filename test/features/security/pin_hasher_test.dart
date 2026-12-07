import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chat_archive/features/security/data/pin_hasher.dart';

void main() {
  const hasher = PinHasher(iterations: 1000);

  test('salt is random and the expected length', () {
    final a = hasher.generateSalt();
    final b = hasher.generateSalt();
    expect(a.length, PinHasher.saltLength);
    expect(a, isNot(equals(b)));
  });

  test('same PIN and salt give the same hash', () async {
    final salt = hasher.generateSalt();
    final first = await hasher.derive('482915', salt);
    final second = await hasher.derive('482915', salt);
    expect(first, equals(second));
    expect(first.length, 32);
  });

  test('different salt or PIN changes the hash', () async {
    final salt = hasher.generateSalt();
    final base = await hasher.derive('482915', salt);
    final otherSalt = await hasher.derive('482915', hasher.generateSalt());
    final otherPin = await hasher.derive('482916', salt);
    expect(base, isNot(equals(otherSalt)));
    expect(base, isNot(equals(otherPin)));
  });

  test('iteration count changes the hash', () async {
    final salt = hasher.generateSalt();
    final low = await hasher.derive('482915', salt, iterations: 1000);
    final high = await hasher.derive('482915', salt, iterations: 1001);
    expect(low, isNot(equals(high)));
  });

  test('constantTimeEquals', () {
    expect(PinHasher.constantTimeEquals([1, 2, 3], [1, 2, 3]), isTrue);
    expect(PinHasher.constantTimeEquals([1, 2, 3], [1, 2, 4]), isFalse);
    expect(PinHasher.constantTimeEquals([1, 2], [1, 2, 3]), isFalse);
    expect(
      PinHasher.constantTimeEquals(Uint8List(0), Uint8List(0)),
      isTrue,
    );
  });
}
