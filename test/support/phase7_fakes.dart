import 'dart:typed_data';

import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/features/avatars/application/avatar_service.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:chat_archive/features/settings/data/settings_store.dart';

class MemorySettingsStore implements SettingsStore {
  Map<String, Object?> data = {};
  int writes = 0;
  Object? failWith;

  @override
  Future<Map<String, Object?>> read() async => Map<String, Object?>.from(data);

  @override
  Future<void> write(Map<String, Object?> value) async {
    writes++;
    final failure = failWith;
    if (failure != null) throw failure;
    data = Map<String, Object?>.from(value);
  }
}

class FakeAvatarProcessor implements AvatarImageProcessor {
  FakeAvatarProcessor({this.error});

  Object? error;
  int calls = 0;
  Uint8List result = Uint8List.fromList([9, 8, 7, 6]);

  @override
  Future<Uint8List> toAvatarJpeg(Uint8List source) async {
    calls++;
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }
}

class FakeAvatarPicker implements AvatarImagePicker {
  Uint8List? bytes;
  Object? error;
  bool cleaned = false;

  @override
  Future<Uint8List?> pickImage() async {
    final failure = error;
    if (failure != null) throw failure;
    return bytes;
  }

  @override
  Future<void> cleanup() async => cleaned = true;
}

ImportRow mediaRow(
  int seq,
  String name,
  MediaKind kind, {
  Availability availability = Availability.available,
  int size = 10,
  DateTime? at,
  String sender = 'A',
}) {
  return ImportRow(
    seq: seq,
    sentAt: at ?? DateTime.utc(2026, 3, 1).add(Duration(minutes: seq)),
    kind: MessageKind.media,
    body: '',
    sender: sender,
    media: ImportMedia(
      originalFilename: name,
      kind: kind,
      availability: availability,
      relativePath: availability == Availability.available
          ? 'chats/x/media/$name'
          : null,
      sizeBytes: availability == Availability.available ? size : null,
    ),
  );
}
