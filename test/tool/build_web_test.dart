import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../tool/build_web.dart';

void main() {
  test(
    'generates URL-safe entries from build output and excludes worker files',
    () async {
      final root = Directory.systemTemp.createTempSync('canvokeep_web_build_');
      addTearDown(() => root.deleteSync(recursive: true));

      File('${root.path}/index.html').writeAsStringSync('<html></html>');
      File('${root.path}/service-worker.js').writeAsStringSync('worker');
      File('${root.path}/precache_manifest.json').writeAsStringSync('stale');
      File('${root.path}/.last_build_id').writeAsStringSync('build');
      File('${root.path}/main.dart.js').writeAsStringSync('app');
      File('${root.path}/sqlite3.wasm').writeAsBytesSync([0]);
      File('${root.path}/assets/font file.otf')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([0]);
      File('${root.path}/assets/photo #100%.png').writeAsBytesSync([0]);

      final count = await generatePrecacheManifest(root);
      final manifest = jsonDecode(
        File('${root.path}/precache_manifest.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final entries = (manifest['entries'] as List<dynamic>).cast<String>();

      expect(count, 5);
      expect(
        entries,
        [
          'assets/font%20file.otf',
          'assets/photo%20%23100%25.png',
          'index.html',
          'main.dart.js',
          'sqlite3.wasm',
        ]..sort(),
      );
      expect(entries, isNot(contains('precache_manifest.json')));
      expect(entries, isNot(contains('service-worker.js')));
      expect(entries, isNot(contains('.last_build_id')));
      expect(entries.every((path) => !p.isAbsolute(path)), isTrue);
      expect(entries.every((path) => !path.contains(r'\')), isTrue);
    },
  );

  test(
    'refuses to write a manifest without the custom service worker',
    () async {
      final root = Directory.systemTemp.createTempSync('canvokeep_web_build_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/index.html').writeAsStringSync('<html></html>');

      await expectLater(
        generatePrecacheManifest(root),
        throwsA(isA<StateError>()),
      );
    },
  );
}
