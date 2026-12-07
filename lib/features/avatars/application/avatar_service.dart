// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../../data/repositories/avatar_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../domain/avatar_ref.dart';
import '../domain/built_in_avatars.dart';

const maxAvatarSourceBytes = 25 * 1024 * 1024;

class AvatarImageException implements Exception {
  const AvatarImageException(this.message);

  final String message;

  @override
  String toString() => 'AvatarImageException: $message';
}

abstract class AvatarImageProcessor {
  Future<Uint8List> toAvatarJpeg(Uint8List source);
}

abstract class AvatarImagePicker {
  Future<Uint8List?> pickImage();

  Future<void> cleanup();
}

class FilePickerAvatarImagePicker implements AvatarImagePicker {
  const FilePickerAvatarImagePicker();

  @override
  Future<Uint8List?> pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    if (file.size > maxAvatarSourceBytes) {
      throw const AvatarImageException('Image is too large');
    }
    return file.bytes;
  }

  @override
  Future<void> cleanup() async {
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } catch (_) {}
  }
}

class UiAvatarImageProcessor implements AvatarImageProcessor {
  const UiAvatarImageProcessor({this.size = 256});

  final int size;

  @override
  Future<Uint8List> toAvatarJpeg(Uint8List source) async {
    if (source.isEmpty || source.length > maxAvatarSourceBytes) {
      throw const AvatarImageException('Unsupported image size');
    }

    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? decoded;
    ui.Image? square;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(source);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final w = descriptor.width;
      final h = descriptor.height;
      if (w <= 0 || h <= 0) throw const AvatarImageException('Empty image');

      final shorter = math.min(w, h);
      int? targetWidth;
      int? targetHeight;
      if (shorter > size) {
        if (w <= h) {
          targetWidth = size;
        } else {
          targetHeight = size;
        }
      }
      codec = await descriptor.instantiateCodec(
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      decoded = (await codec.getNextFrame()).image;

      final iw = decoded.width;
      final ih = decoded.height;
      final side = math.min(iw, ih);
      final out = math.min(side, size);

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final target = ui.Rect.fromLTWH(0, 0, out.toDouble(), out.toDouble());
      canvas.drawRect(target, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      canvas.drawImageRect(
        decoded,
        ui.Rect.fromLTWH(
          (iw - side) / 2,
          (ih - side) / 2,
          side.toDouble(),
          side.toDouble(),
        ),
        target,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      final picture = recorder.endRecording();
      square = await picture.toImage(out, out);
      picture.dispose();

      final raw = await square.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (raw == null) {
        throw const AvatarImageException('Could not read pixels');
      }
      final pixels = raw.buffer.asUint8List(
        raw.offsetInBytes,
        raw.lengthInBytes,
      );
      return await Isolate.run(() => _encodeJpeg(pixels, out, out));
    } on AvatarImageException {
      rethrow;
    } catch (_) {
      throw const AvatarImageException('Unsupported image');
    } finally {
      square?.dispose();
      decoded?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }
}

Uint8List _encodeJpeg(Uint8List rgba, int width, int height) {
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}

class AvatarService {
  // Keep the public named arguments stable while initializing private fields.
 
  AvatarService({
    required PrivateStorage storage,
    required AvatarRepository repository,
    required AvatarImageProcessor processor,
    DateTime Function()? clock,
  }) : _storage = storage,
       _repository = repository,
       _processor = processor,
       _clock = clock ?? DateTime.now;

  final PrivateStorage _storage;
  final AvatarRepository _repository;
  final AvatarImageProcessor _processor;
  final DateTime Function() _clock;

  Future<void> setFromImageBytes(int conversationId, Uint8List bytes) async {
    final jpeg = await _processor.toAvatarJpeg(bytes);

    final directory = Directory(
      p.join(_storage.conversationDir(conversationId).path, 'avatar'),
    );
    await directory.create(recursive: true);
    final name = 'avatar_${_clock().microsecondsSinceEpoch}.jpg';
    final target = File(p.join(directory.path, name));
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(jpeg, flush: true);
    await temp.rename(target.path);

    final previous = await _repository.get(conversationId);
    await _repository.set(
      conversationId,
      p.posix.join(
        _storage.relativeConversationDir(conversationId),
        'avatar',
        name,
      ),
    );
    await _deleteStoredPhoto(conversationId, previous);
  }

  Future<void> setBuiltIn(int conversationId, String avatarId) async {
    if (builtInAvatarById(avatarId) == null) {
      throw ArgumentError.value(
        avatarId,
        'avatarId',
        'Unknown built-in avatar',
      );
    }
    final previous = await _repository.get(conversationId);
    await _repository.set(conversationId, builtInReference(avatarId));
    await _deleteStoredPhoto(conversationId, previous);
  }

  Future<void> remove(int conversationId) async {
    final previous = await _repository.get(conversationId);
    await _repository.set(conversationId, null);
    await _deleteStoredPhoto(conversationId, previous);
  }

  Future<bool> pickAndSet(int conversationId, AvatarImagePicker picker) async {
    try {
      final bytes = await picker.pickImage();
      if (bytes == null) return false;
      await setFromImageBytes(conversationId, bytes);
      return true;
    } finally {
      await picker.cleanup();
    }
  }

  Future<void> _deleteStoredPhoto(int conversationId, String? reference) async {
    final file = resolveAvatarFile(_storage, reference);
    if (file == null) return;
    final avatarDir = p.join(
      _storage.conversationDir(conversationId).path,
      'avatar',
    );
    if (!p.isWithin(avatarDir, file.path)) return;
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      return;
    }
  }
}
