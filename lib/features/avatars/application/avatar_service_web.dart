import 'dart:typed_data';

import '../../../data/repositories/avatar_repository.dart';
import '../../../data/storage/private_storage.dart';
import '../domain/avatar_ref.dart';
import '../domain/built_in_avatars.dart';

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
  Future<Uint8List?> pickImage() async => null;

  @override
  Future<void> cleanup() async {}
}

class UiAvatarImageProcessor implements AvatarImageProcessor {
  const UiAvatarImageProcessor({this.size = 256});

  final int size;

  @override
  Future<Uint8List> toAvatarJpeg(Uint8List source) async =>
      throw const AvatarImageException(
        'Photo avatars are not available on Web yet.',
      );
}

class AvatarService {
  AvatarService({
    required PrivateStorage storage,
    required this._repository,
    required AvatarImageProcessor processor,
  });

  final AvatarRepository _repository;

  Future<void> setFromImageBytes(int conversationId, Uint8List bytes) async =>
      throw const AvatarImageException(
        'Photo avatars are not available on Web yet.',
      );

  Future<void> setBuiltIn(int conversationId, String avatarId) async {
    if (builtInAvatarById(avatarId) == null) {
      throw ArgumentError.value(
        avatarId,
        'avatarId',
        'Unknown built-in avatar',
      );
    }
    await _repository.set(conversationId, builtInReference(avatarId));
  }

  Future<void> remove(int conversationId) async {
    await _repository.set(conversationId, null);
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
}
