import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

Future<void> main(List<String> arguments) async {
  final projectRoot = File.fromUri(Platform.script).parent.parent;
  final process = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
      '--no-web-resources-cdn',
      '--web-content-hash',
      ...arguments,
    ],
    workingDirectory: projectRoot.path,
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  final exitCode = await process.exitCode;
  if (exitCode != 0) {
    exit(exitCode);
  }

  final count = await generatePrecacheManifest(
    Directory(p.join(projectRoot.path, 'build', 'web')),
  );
  stdout.writeln('Generated build/web/precache_manifest.json ($count assets).');
}

Future<int> generatePrecacheManifest(Directory buildDirectory) async {
  final root = buildDirectory.absolute;
  for (final requiredFile in ['index.html', 'service-worker.js']) {
    if (!await File(p.join(root.path, requiredFile)).exists()) {
      throw StateError(
        'Flutter Web build is missing ${p.join(root.path, requiredFile)}.',
      );
    }
  }

  final paths = <String>[];
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;

    final segments = p.split(p.relative(entity.path, from: root.path));
    final relativePath = segments.join('/');
    if (relativePath == 'precache_manifest.json' ||
        relativePath == 'service-worker.js' ||
        relativePath == '.last_build_id') {
      continue;
    }
    paths.add(segments.map(Uri.encodeComponent).join('/'));
  }
  paths.sort();

  final manifest = File(p.join(root.path, 'precache_manifest.json'));
  await manifest.writeAsString(
    '${jsonEncode({'entries': paths})}\n',
    encoding: utf8,
  );
  return paths.length;
}
