import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'blob_store.dart';

class WebRoot {
  const WebRoot(this.path);
  final String path;
}

class PrivateStorage implements BlobStore {
  PrivateStorage(this.root);

  final WebRoot root;

  static Future<PrivateStorage> open() async =>
      PrivateStorage(const WebRoot('/canvokeep'));

  String relativeConversationDir(int id) => 'chats/$id';

  WebRoot conversationDir(int id) => WebRoot('${root.path}/chats/$id');

  WebRoot resolve(String relativePath) => WebRoot('${root.path}/$relativePath');

  static const _databaseName = 'canvokeep-blobs';
  static const _storeName = 'blobs';

  Future<web.IDBDatabase> _open() {
    final completer = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open(_databaseName, 1);
    request.onupgradeneeded = ((web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_storeName)) {
        db.createObjectStore(_storeName);
      }
    }).toJS;
    request.onsuccess = ((web.Event _) {
      completer.complete(request.result as web.IDBDatabase);
    }).toJS;
    request.onerror = ((web.Event _) {
      completer.completeError(
        request.error ?? Exception('IndexedDB open failed'),
      );
    }).toJS;
    return completer.future;
  }

  Future<void> _transaction(
    String mode,
    void Function(web.IDBObjectStore store) operation,
  ) async {
    final db = await _open();
    try {
      final completer = Completer<void>();
      final tx = db.transaction(_storeName.toJS, mode);
      tx.oncomplete = ((web.Event _) => completer.complete()).toJS;
      tx.onerror = ((web.Event _) => completer.completeError(
        tx.error ?? Exception('IndexedDB error'),
      )).toJS;
      operation(tx.objectStore(_storeName));
      await completer.future;
    } finally {
      db.close();
    }
  }

  @override
  Future<void> write(String key, List<int> bytes) => _transaction(
    'readwrite',
    (store) => store.put(Uint8List.fromList(bytes).toJS, key.toJS),
  );

  @override
  Future<List<int>?> read(String key) async {
    final db = await _open();
    try {
      final completer = Completer<List<int>?>();
      final tx = db.transaction(_storeName.toJS, 'readonly');
      final request = tx.objectStore(_storeName).get(key.toJS);
      request.onsuccess = ((web.Event _) {
        final value = request.result?.dartify();
        if (value is Uint8List) {
          completer.complete(value);
        } else if (value is List) {
          completer.complete(value.cast<int>());
        } else {
          completer.complete(null);
        }
      }).toJS;
      request.onerror = ((web.Event _) {
        completer.completeError(
          request.error ?? Exception('IndexedDB read failed'),
        );
      }).toJS;
      return await completer.future;
    } finally {
      db.close();
    }
  }

  @override
  Future<void> delete(String key) =>
      _transaction('readwrite', (store) => store.delete(key.toJS));

  @override
  Future<bool> exists(String key) async => (await read(key)) != null;

  @override
  Future<List<String>> list({int? conversationId}) async {
    final db = await _open();
    try {
      final completer = Completer<List<String>>();
      final tx = db.transaction(_storeName.toJS, 'readonly');
      final request = tx.objectStore(_storeName).getAllKeys();
      request.onsuccess = ((web.Event _) {
        final keys = request.result?.dartify();
        final prefix = conversationId == null ? null : 'chats/$conversationId/';
        final values = keys is List
            ? keys
                  .map((key) => key.toString())
                  .where((key) => prefix == null || key.startsWith(prefix))
                  .toList()
            : <String>[];
        completer.complete(values);
      }).toJS;
      request.onerror = ((web.Event _) {
        completer.completeError(
          request.error ?? Exception('IndexedDB list failed'),
        );
      }).toJS;
      return await completer.future;
    } finally {
      db.close();
    }
  }

  @override
  Future<int> calculateUsage({int? conversationId}) async {
    var total = 0;
    for (final key in await list(conversationId: conversationId)) {
      final bytes = await read(key);
      if (bytes != null) total += bytes.length;
    }
    return total;
  }

  @override
  Future<void> deleteConversation(int id) async {
    for (final key in await list(conversationId: id)) {
      await delete(key);
    }
  }

  Future<void> sweepOrphans(Set<int> validIds) async {
    for (final key in await list()) {
      final parts = key.split('/');
      if (parts.length < 2 || parts.first != 'chats') continue;
      final id = int.tryParse(parts[1]);
      if (id == null || !validIds.contains(id)) await delete(key);
    }
  }

  @override
  Future<void> cleanupOrphans(Set<int> validConversationIds) =>
      sweepOrphans(validConversationIds);
}
