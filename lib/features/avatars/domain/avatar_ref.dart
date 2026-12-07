import 'dart:io';

import '../../../data/storage/private_storage.dart';
import 'built_in_avatars.dart';

const builtInPrefix = 'builtin:';

sealed class AvatarRef {
  const AvatarRef();
}

class InitialsAvatarRef extends AvatarRef {
  const InitialsAvatarRef();
}

class BuiltInAvatarRef extends AvatarRef {
  const BuiltInAvatarRef(this.avatar);

  final BuiltInAvatar avatar;
}

class PhotoAvatarRef extends AvatarRef {
  const PhotoAvatarRef(this.relativePath);

  final String relativePath;
}

AvatarRef parseAvatarRef(String? raw) {
  if (raw == null || raw.isEmpty) return const InitialsAvatarRef();
  if (raw.startsWith(builtInPrefix)) {
    final avatar = builtInAvatarById(raw.substring(builtInPrefix.length));
    return avatar == null
        ? const InitialsAvatarRef()
        : BuiltInAvatarRef(avatar);
  }
  return PhotoAvatarRef(raw);
}

String builtInReference(String avatarId) => '$builtInPrefix$avatarId';

File? resolveAvatarFile(PrivateStorage storage, String? raw) {
  final ref = parseAvatarRef(raw);
  if (ref is! PhotoAvatarRef) return null;
  try {
    return storage.resolve(ref.relativePath);
  } on ArgumentError {
    return null;
  }
}
