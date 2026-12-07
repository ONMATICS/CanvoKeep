import 'dart:typed_data';

import 'package:chat_archive/features/avatars/application/avatar_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const processor = UiAvatarImageProcessor();

  Uint8List png(int w, int h) =>
      Uint8List.fromList(img.encodePng(img.Image(width: w, height: h)));

  test('crops a landscape photo to a 256 px square JPEG', () async {
    final out = await processor.toAvatarJpeg(png(800, 400));

    final decoded = img.decodeJpg(out)!;
    expect(decoded.width, 256);
    expect(decoded.height, 256);
  });

  test('crops a portrait photo to a square', () async {
    final decoded = img.decodeJpg(await processor.toAvatarJpeg(png(300, 900)))!;

    expect(decoded.width, 256);
    expect(decoded.height, 256);
  });

  test('does not upscale small images', () async {
    final decoded = img.decodeJpg(await processor.toAvatarJpeg(png(100, 80)))!;

    expect(decoded.width, 80);
    expect(decoded.height, 80);
  });

  test('rejects data that is not an image', () async {
    await expectLater(
      processor.toAvatarJpeg(Uint8List.fromList(List.filled(64, 3))),
      throwsA(isA<AvatarImageException>()),
    );
    await expectLater(
      processor.toAvatarJpeg(Uint8List(0)),
      throwsA(isA<AvatarImageException>()),
    );
  });
}
