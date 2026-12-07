import 'package:drift/drift.dart';

import '../db/app_database.dart';

enum DateJumpKind { exact, earlier, beforeStart, empty }

class DateLookup {
  const DateLookup(
    this.kind, {
    this.messageId,
    this.messageDate,
    this.firstMessageId,
    this.firstMessageDate,
  });

  final DateJumpKind kind;
  final int? messageId;
  final DateTime? messageDate;
  final int? firstMessageId;
  final DateTime? firstMessageDate;
}

class MessageNavigationRepository {
  MessageNavigationRepository(this._db);

  final AppDatabase _db;

  Future<DateLookup> lookup(int conversationId, DateTime day) async {
    final dayStart = DateTime.utc(day.year, day.month, day.day);
    final nextDay = DateTime.utc(day.year, day.month, day.day + 1);
    final m = _db.messages;

    final onDay = await (_db.select(m)
          ..where((t) =>
              t.conversationId.equals(conversationId) &
              t.sentAt.isBiggerOrEqualValue(dayStart) &
              t.sentAt.isSmallerThanValue(nextDay))
          ..orderBy([
            (t) => OrderingTerm.asc(t.sentAt),
            (t) => OrderingTerm.asc(t.seq),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (onDay != null) {
      return DateLookup(DateJumpKind.exact, messageId: onDay.id, messageDate: onDay.sentAt.toUtc());
    }

    final before = await (_db.select(m)
          ..where((t) =>
              t.conversationId.equals(conversationId) & t.sentAt.isSmallerThanValue(dayStart))
          ..orderBy([
            (t) => OrderingTerm.desc(t.sentAt),
            (t) => OrderingTerm.desc(t.seq),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (before != null) {
      return DateLookup(DateJumpKind.earlier, messageId: before.id, messageDate: before.sentAt.toUtc());
    }

    final first = await (_db.select(m)
          ..where((t) => t.conversationId.equals(conversationId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.sentAt),
            (t) => OrderingTerm.asc(t.seq),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (first == null) return const DateLookup(DateJumpKind.empty);
    return DateLookup(
      DateJumpKind.beforeStart,
      firstMessageId: first.id,
      firstMessageDate: first.sentAt.toUtc(),
    );
  }
}
