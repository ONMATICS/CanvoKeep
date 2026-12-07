import 'dart:io';

import 'package:chat_archive/data/storage/private_storage.dart';
import 'package:chat_archive/features/avatars/domain/avatar_ref.dart';
import 'package:chat_archive/features/avatars/domain/built_in_avatars.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  late PrivateStorage storage;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('wa_avatar_ref_test_');
    storage = PrivateStorage(tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('parseAvatarRef', () {
    test('no reference means initials', () {
      expect(parseAvatarRef(null), isA<InitialsAvatarRef>());
      expect(parseAvatarRef(''), isA<InitialsAvatarRef>());
    });

    test('built-in references resolve to their avatar', () {
      final ref = parseAvatarRef(builtInReference('paw'));

      expect(ref, isA<BuiltInAvatarRef>());
      expect((ref as BuiltInAvatarRef).avatar.id, 'paw');
    });

    test('an unknown built-in falls back to initials', () {
      expect(
        parseAvatarRef('builtin:does-not-exist'),
        isA<InitialsAvatarRef>(),
      );
    });

    test('anything else is a stored photo path', () {
      final ref = parseAvatarRef('chats/4/avatar/avatar_1.jpg');

      expect(ref, isA<PhotoAvatarRef>());
      expect(
        (ref as PhotoAvatarRef).relativePath,
        'chats/4/avatar/avatar_1.jpg',
      );
    });

    test('built-in avatars have unique ids', () {
      expect(
        builtInAvatars.map((a) => a.id).toSet().length,
        builtInAvatars.length,
      );
      expect(builtInAvatarById('moon'), isNotNull);
      expect(builtInAvatarById('missing'), isNull);
    });
  });

  group('resolveAvatarFile', () {
    test('resolves a stored photo inside private storage', () {
      final file = resolveAvatarFile(storage, 'chats/4/avatar/avatar_1.jpg');

      expect(
        file!.path,
        p.join(tmp.path, 'chats', '4', 'avatar', 'avatar_1.jpg'),
      );
    });

    test('built-in and empty references have no file', () {
      expect(resolveAvatarFile(storage, builtInReference('star')), isNull);
      expect(resolveAvatarFile(storage, null), isNull);
    });

    test('paths that escape private storage are rejected', () {
      for (final bad in [
        '../outside.jpg',
        'chats/../../outside.jpg',
        '/etc/passwd',
      ]) {
        expect(resolveAvatarFile(storage, bad), isNull, reason: bad);
      }
    });
  });
}
