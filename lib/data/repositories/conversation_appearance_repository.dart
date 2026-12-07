import 'dart:convert';

import 'package:drift/drift.dart';

import '../../features/appearance/domain/conversation_appearance.dart';
import '../db/app_database.dart';

class ConversationAppearanceRepository {
  ConversationAppearanceRepository(this._db);

  final AppDatabase _db;

  Stream<ConversationAppearance> watch(int conversationId) {
    return (_db.select(_db.conversations)
          ..where((c) => c.id.equals(conversationId)))
        .watchSingleOrNull()
        .map((c) => ConversationAppearance.fromThemeJson(c?.themeJson))
        .distinct();
  }

  Future<ConversationAppearance> load(int conversationId) async {
    final row = await (_db.select(
      _db.conversations,
    )..where((c) => c.id.equals(conversationId))).getSingleOrNull();
    return ConversationAppearance.fromThemeJson(row?.themeJson);
  }

  Future<void> save(int conversationId, ConversationAppearance appearance) {
    return _db.transaction(() async {
      final row = await (_db.select(
        _db.conversations,
      )..where((c) => c.id.equals(conversationId))).getSingleOrNull();
      if (row == null) return;

      final merged = appearance.applyTo(decodeThemeJson(row.themeJson));
      await (_db.update(
        _db.conversations,
      )..where((c) => c.id.equals(conversationId))).write(
        ConversationsCompanion(
          themeJson: Value(merged.isEmpty ? null : jsonEncode(merged)),
        ),
      );
    });
  }

  Future<void> reset(int conversationId) =>
      save(conversationId, const ConversationAppearance());
}
