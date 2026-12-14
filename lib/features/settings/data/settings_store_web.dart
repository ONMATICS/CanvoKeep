import 'dart:convert';

import 'package:web/web.dart' as web;

import 'settings_store_contract.dart';

class WebSettingsStore implements SettingsStore {
  WebSettingsStore({this.storageKey = 'canvokeep.settings'});
  final String storageKey;

  @override
  Future<Map<String, Object?>> read() async {
    final raw = web.window.localStorage.getItem(storageKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, Object?>.from(decoded);
    } on FormatException {
      return {};
    }
    return {};
  }

  @override
  Future<void> write(Map<String, Object?> data) async {
    web.window.localStorage.setItem(storageKey, jsonEncode(data));
  }
}

class MemorySettingsStore implements SettingsStore {
  Map<String, Object?> _data = const {};

  @override
  Future<Map<String, Object?>> read() async => Map<String, Object?>.from(_data);

  @override
  Future<void> write(Map<String, Object?> data) async {
    _data = Map<String, Object?>.from(data);
  }
}
