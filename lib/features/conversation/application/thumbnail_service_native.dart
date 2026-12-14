import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../../data/repositories/message_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../domain/chat_message.dart';

enum ThumbnailStatus { ready, missing, invalid, failed }

class ThumbnailResult {
  const ThumbnailResult(this.status, [this.file]);

  final ThumbnailStatus status;
  final File? file;
}

class ThumbnailService {
  ThumbnailService({
    required this._storage,
    required this._messages,
    this.targetWidth = 480,
    this.maxConcurrent = 2,
    this.maxSourceBytes = 64 * 1024 * 1024,
  });

  final PrivateStorage _storage;
  final MessageRepository _messages;
  final int targetWidth;
  final int maxConcurrent;
  final int maxSourceBytes;

  final Map<int, Future<ThumbnailResult>> _inFlight = {};
  final Set<int> _failed = {};
  final List<Completer<void>> _waiters = [];
  int _active = 0;

  Future<ThumbnailResult> ensure(int conversationId, ChatAttachment attachment) {
    if (_failed.contains(attachment.id)) {
      return Future.value(const ThumbnailResult(ThumbnailStatus.failed));
    }
    return _inFlight.putIfAbsent(
      attachment.id,
      () => _generate(conversationId, attachment).whenComplete(() {
        _inFlight.remove(attachment.id);
      }),
    );
  }

  Future<ThumbnailResult> _generate(int conversationId, ChatAttachment a) async {
    final relative = a.localPath;
    if (relative == null || relative.isEmpty) {
      return const ThumbnailResult(ThumbnailStatus.missing);
    }

    final File source;
    final File target;
    try {
      source = _storage.resolve(relative);
      target = _storage.resolve(_thumbnailRelativePath(conversationId, a));
    } on ArgumentError {
      return const ThumbnailResult(ThumbnailStatus.invalid);
    }

    if (!await source.exists()) return const ThumbnailResult(ThumbnailStatus.missing);
    if (await target.exists() && await target.length() > 0) {
      return ThumbnailResult(ThumbnailStatus.ready, target);
    }

    await _acquire();
    try {
      if (await source.length() > maxSourceBytes) {
        _failed.add(a.id);
        return const ThumbnailResult(ThumbnailStatus.failed);
      }
      final encoded = await _renderThumbnail(await source.readAsBytes(), _isJpeg(a.originalFilename));
      await target.parent.create(recursive: true);
      final temp = File('${target.path}.tmp');
      await temp.writeAsBytes(encoded, flush: true);
      await temp.rename(target.path);
      await _messages.setThumbnailPath(a.id, _thumbnailRelativePath(conversationId, a));
      return ThumbnailResult(ThumbnailStatus.ready, target);
    } catch (_) {
      _failed.add(a.id);
      return const ThumbnailResult(ThumbnailStatus.failed);
    } finally {
      _release();
    }
  }

  Future<Uint8List> _renderThumbnail(Uint8List bytes, bool jpeg) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      codec = await descriptor.instantiateCodec(
        targetWidth: descriptor.width > targetWidth ? targetWidth : null,
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        if (jpeg) {
          final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          if (raw == null) throw StateError('No pixel data');
          final pixels = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
          final width = image.width;
          final height = image.height;
          return await Isolate.run(() => _encodeJpeg(pixels, width, height));
        }
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('No PNG data');
        return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  String _thumbnailRelativePath(int conversationId, ChatAttachment a) => p.posix.join(
        _storage.relativeConversationDir(conversationId),
        'thumbs',
        '${a.id}.${_isJpeg(a.originalFilename) ? 'jpg' : 'png'}',
      );

  static bool _isJpeg(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') || lower.endsWith('.jpeg');
  }

  Future<void> _acquire() async {
    if (_active < maxConcurrent) {
      _active++;
      return;
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    await waiter.future;
  }

  void _release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete();
    } else {
      _active--;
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
  return Uint8List.fromList(img.encodeJpg(image, quality: 82));
}
