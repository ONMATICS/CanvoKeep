import 'dart:convert';

import 'package:drift/drift.dart';

import '../../features/conversation/domain/conversation_details.dart';
import '../db/app_database.dart';
import '../db/enums.dart';

const _ownerKey = 'ownerSender';
const _groupKey = 'isGroup';

class ConversationDetailsRepository {
  ConversationDetailsRepository(this._db);

  final AppDatabase _db;

  Future<ConversationDetails?> load(int conversationId) async {
    final c = await (_db.select(
      _db.conversations,
    )..where((t) => t.id.equals(conversationId))).getSingleOrNull();
    if (c == null) return null;

    final rows = await _db
        .customSelect(
          '''
SELECT a.availability AS availability, COUNT(*) AS c
FROM media_attachments a JOIN messages m ON m.id = a.message_id
WHERE m.conversation_id = ?
GROUP BY a.availability
''',
          variables: [Variable<int>(conversationId)],
        )
        .get();
    final counts = {
      for (final r in rows) r.read<int>('availability'): r.read<int>('c'),
    };

    final custom = c.displayName?.trim();
    return ConversationDetails(
      id: c.id,
      title: (custom != null && custom.isNotEmpty) ? custom : c.originalName,
      originalName: c.originalName,
      importedAt: c.importedAt.toUtc(),
      messageCount: c.messageCount,
      firstMessageAt: c.firstMessageAt?.toUtc(),
      lastMessageAt: c.lastMessageAt?.toUtc(),
      availableMedia: counts[Availability.available.index] ?? 0,
      missingMedia: counts[Availability.missing.index] ?? 0,
      omittedMedia: counts[Availability.omitted.index] ?? 0,
      ownerSender: _ownerFrom(c.themeJson),
      isGroup: _isGroupFrom(c.themeJson),
    );
  }

  Future<List<SenderCount>> senders(
    int conversationId, {
    int limit = 20,
  }) async {
    final rows = await _db
        .customSelect(
          '''
SELECT sender, COUNT(*) AS c FROM messages
WHERE conversation_id = ? AND sender IS NOT NULL
GROUP BY sender ORDER BY c DESC LIMIT ?
''',
          variables: [Variable<int>(conversationId), Variable<int>(limit)],
        )
        .get();
    return [
      for (final r in rows)
        SenderCount(r.read<String>('sender'), r.read<int>('c')),
    ];
  }

  Stream<String?> watchOwner(int conversationId) {
    return (_db.select(_db.conversations)
          ..where((t) => t.id.equals(conversationId)))
        .watchSingleOrNull()
        .map((c) => _ownerFrom(c?.themeJson))
        .distinct();
  }

  Future<void> setOwner(int conversationId, String? sender) async {
    final c = await (_db.select(
      _db.conversations,
    )..where((t) => t.id.equals(conversationId))).getSingleOrNull();
    if (c == null) return;

    final map = _decode(c.themeJson);
    if (sender == null) {
      map.remove(_ownerKey);
    } else {
      map[_ownerKey] = sender;
    }
    await (_db.update(
      _db.conversations,
    )..where((t) => t.id.equals(conversationId))).write(
      ConversationsCompanion(
        themeJson: Value(map.isEmpty ? null : jsonEncode(map)),
      ),
    );
  }

  Future<void> setIsGroup(int conversationId, bool isGroup) async {
    final c = await (_db.select(
      _db.conversations,
    )..where((t) => t.id.equals(conversationId))).getSingleOrNull();
    if (c == null) return;

    final map = _decode(c.themeJson);
    map[_groupKey] = isGroup;
    await (_db.update(_db.conversations)
          ..where((t) => t.id.equals(conversationId)))
        .write(ConversationsCompanion(themeJson: Value(jsonEncode(map))));
  }

  static Map<String, Object?> _decode(String? json) {
    if (json == null || json.isEmpty) return {};
    try {
      final decoded = jsonDecode(json);
      if (decoded is Map) return Map<String, Object?>.from(decoded);
    } catch (_) {}
    return {};
  }

  static String? _ownerFrom(String? json) {
    final value = _decode(json)[_ownerKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  static bool _isGroupFrom(String? json) => _decode(json)[_groupKey] == true;
}
