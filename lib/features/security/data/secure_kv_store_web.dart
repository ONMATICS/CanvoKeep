import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'secure_kv_store_contract.dart';

/// Browser storage is persistent but is not equivalent to Android Keystore
/// or iOS Keychain. Origin JavaScript can read IndexedDB values.
class FlutterSecureKvStore implements SecureKeyValueStore {
  FlutterSecureKvStore({this.databaseName = 'canvokeep-secure-kv'});

  final String databaseName;
  static const _storeName = 'values';

  Future<web.IDBDatabase> _open() {
    final completer = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open(databaseName, 1);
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
  Future<String?> read(String key) async {
    final db = await _open();
    try {
      final completer = Completer<String?>();
      final tx = db.transaction(_storeName.toJS, 'readonly');
      final request = tx.objectStore(_storeName).get(key.toJS);
      request.onsuccess = ((web.Event _) {
        final value = request.result?.dartify();
        completer.complete(value is String ? value : null);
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
  Future<void> write(String key, String value) =>
      _transaction('readwrite', (store) => store.put(value.toJS, key.toJS));

  @override
  Future<void> delete(String key) =>
      _transaction('readwrite', (store) => store.delete(key.toJS));
}
