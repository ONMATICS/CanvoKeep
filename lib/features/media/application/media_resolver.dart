import 'dart:io';

import '../../../data/db/enums.dart';
import '../../../data/storage/private_storage.dart';
import '../../conversation/domain/chat_message.dart';
import '../domain/media_formats.dart';

enum MediaProblem { omitted, notInExport, invalidPath, unsupported, fileMissing }

class MediaResolution {
  const MediaResolution.ok(File this.file) : problem = null;

  const MediaResolution.problem(MediaProblem this.problem) : file = null;

  final File? file;
  final MediaProblem? problem;

  bool get isOk => file != null;
}

class MediaResolver {
  MediaResolver(this._storage);

  final PrivateStorage _storage;

  MediaResolution resolve(
    ChatAttachment attachment, {
    Set<String>? supportedExtensions,
    bool checkExists = true,
  }) {
    switch (attachment.availability) {
      case Availability.omitted:
        return const MediaResolution.problem(MediaProblem.omitted);
      case Availability.missing:
        return const MediaResolution.problem(MediaProblem.notInExport);
      case Availability.available:
        break;
    }

    final path = attachment.localPath;
    if (path == null || path.isEmpty) {
      return const MediaResolution.problem(MediaProblem.invalidPath);
    }

    final File file;
    try {
      file = _storage.resolve(path);
    } on ArgumentError {
      return const MediaResolution.problem(MediaProblem.invalidPath);
    }

    if (supportedExtensions != null &&
        !supportedExtensions.contains(mediaExtensionOf(attachment.originalFilename))) {
      return const MediaResolution.problem(MediaProblem.unsupported);
    }
    if (checkExists && !file.existsSync()) {
      return const MediaResolution.problem(MediaProblem.fileMissing);
    }
    return MediaResolution.ok(file);
  }
}

String mediaProblemMessage(MediaProblem problem) {
  switch (problem) {
    case MediaProblem.omitted:
      return 'This media was omitted from the export.';
    case MediaProblem.notInExport:
      return 'This attachment wasn’t included in the export.';
    case MediaProblem.invalidPath:
      return 'This file’s location is invalid.';
    case MediaProblem.unsupported:
      return 'This format can’t be played in the app.';
    case MediaProblem.fileMissing:
      return 'This file is missing from app storage.';
  }
}
