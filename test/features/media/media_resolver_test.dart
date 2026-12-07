import 'dart:io';

import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/conversation/domain/chat_message.dart';
import 'package:chat_archive/features/media/application/media_resolver.dart';
import 'package:chat_archive/features/media/domain/media_formats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  late MediaResolver resolver;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('wa_resolver_test_');
    resolver = MediaResolver(PrivateStorage(tmp));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  ChatAttachment attachment({
    String name = 'a.opus',
    MediaKind kind = MediaKind.audio,
    Availability availability = Availability.available,
    String? path,
  }) {
    return ChatAttachment(
      id: 1,
      originalFilename: name,
      kind: kind,
      availability: availability,
      localPath: path,
    );
  }

  File createFile(String relative) {
    final file = File(p.join(tmp.path, relative))..createSync(recursive: true);
    return file..writeAsBytesSync([1, 2, 3]);
  }

  test('resolves an available file inside private storage', () {
    final file = createFile('chats/1/media/a.opus');

    final result = resolver.resolve(attachment(path: 'chats/1/media/a.opus'));

    expect(result.isOk, isTrue);
    expect(result.file!.path, p.normalize(file.path));
  });

  test('reports omitted and not-in-export attachments', () {
    expect(
      resolver.resolve(attachment(availability: Availability.omitted)).problem,
      MediaProblem.omitted,
    );
    expect(
      resolver.resolve(attachment(availability: Availability.missing)).problem,
      MediaProblem.notInExport,
    );
  });

  test('rejects a missing or empty path', () {
    expect(resolver.resolve(attachment()).problem, MediaProblem.invalidPath);
    expect(resolver.resolve(attachment(path: '')).problem, MediaProblem.invalidPath);
  });

  test('rejects paths that escape private storage', () {
    for (final bad in ['../outside.opus', 'chats/../../outside.opus', '/etc/passwd']) {
      expect(resolver.resolve(attachment(path: bad)).problem, MediaProblem.invalidPath, reason: bad);
    }
  });

  test('reports a file that is recorded but absent on disk', () {
    final result = resolver.resolve(attachment(path: 'chats/1/media/gone.opus'));

    expect(result.problem, MediaProblem.fileMissing);
  });

  test('skips the disk check when asked', () {
    final result = resolver.resolve(attachment(path: 'chats/1/media/gone.opus'), checkExists: false);

    expect(result.isOk, isTrue);
  });

  test('flags unsupported formats before touching the disk', () {
    final audio = resolver.resolve(
      attachment(name: 'voice.amr', path: 'chats/1/media/voice.amr'),
      supportedExtensions: audioPlaybackExtensions,
    );
    final video = resolver.resolve(
      attachment(name: 'clip.mkv', kind: MediaKind.video, path: 'chats/1/media/clip.mkv'),
      supportedExtensions: videoPlaybackExtensions,
    );

    expect(audio.problem, MediaProblem.unsupported);
    expect(video.problem, MediaProblem.unsupported);
  });

  test('every problem has a user-facing message', () {
    for (final problem in MediaProblem.values) {
      expect(mediaProblemMessage(problem), isNotEmpty);
    }
  });

  group('formats', () {
    test('audio and video support matches the product list', () {
      for (final ext in ['opus', 'ogg', 'mp3', 'm4a', 'aac', 'wav']) {
        expect(audioPlaybackExtensions, contains(ext));
      }
      for (final ext in ['mp4', 'mov', 'm4v', '3gp']) {
        expect(videoPlaybackExtensions, contains(ext));
      }
      expect(audioPlaybackExtensions, isNot(contains('amr')));
      expect(videoPlaybackExtensions, isNot(contains('mkv')));
    });

    test('mediaExtensionOf handles odd names', () {
      expect(mediaExtensionOf('PTT-20260702-WA0000.OPUS'), 'opus');
      expect(mediaExtensionOf('noextension'), '');
      expect(mediaExtensionOf('trailing.'), '');
      expect(mediaExtensionOf('رسالة 📜.mp3'), 'mp3');
    });

    test('voice notes are told apart from audio files', () {
      expect(isVoiceNote('PTT-20260702-WA0000.opus'), isTrue);
      expect(isVoiceNote('note.opus'), isTrue);
      expect(isVoiceNote('AUD-20260702-WA0001.mp3'), isFalse);
      expect(isVoiceNote('song.m4a'), isFalse);
    });
  });
}
