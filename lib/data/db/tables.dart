import 'package:drift/drift.dart';

class Conversations extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get originalName => text()();
  TextColumn get displayName => text().nullable()();
  TextColumn get avatarPath => text().nullable()();
  TextColumn get themeJson => text().nullable()();
  DateTimeColumn get importedAt => dateTime()();
  DateTimeColumn get firstMessageAt => dateTime().nullable()();
  DateTimeColumn get lastMessageAt => dateTime().nullable()();
  IntColumn get messageCount => integer().withDefault(const Constant(0))();
  IntColumn get importStatus => integer().withDefault(const Constant(0))();
  TextColumn get archiveFingerprint => text().unique()();
}

@TableIndex(name: 'idx_messages_conv_sent', columns: {#conversationId, #sentAt, #seq})
class Messages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get conversationId =>
      integer().references(Conversations, #id, onDelete: KeyAction.cascade)();
  IntColumn get seq => integer()();
  TextColumn get sender => text().nullable()();
  TextColumn get body => text().withDefault(const Constant(''))();
  DateTimeColumn get sentAt => dateTime()();
  IntColumn get type => integer()();
  TextColumn get metadataJson => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {conversationId, seq},
      ];
}

@TableIndex(name: 'idx_media_message', columns: {#messageId})
class MediaAttachments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get messageId =>
      integer().references(Messages, #id, onDelete: KeyAction.cascade)();
  TextColumn get originalFilename => text().withDefault(const Constant(''))();
  IntColumn get mediaType => integer()();
  TextColumn get localPath => text().nullable()();
  TextColumn get thumbnailPath => text().nullable()();
  IntColumn get sizeBytes => integer().nullable()();
  IntColumn get availability => integer()();
}

class ReadingPositions extends Table {
  IntColumn get conversationId =>
      integer().references(Conversations, #id, onDelete: KeyAction.cascade)();
  IntColumn get lastReadMessageId =>
      integer().nullable().references(Messages, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {conversationId};
}

class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get conversationId =>
      integer().references(Conversations, #id, onDelete: KeyAction.cascade)();
  IntColumn get messageId =>
      integer().references(Messages, #id, onDelete: KeyAction.cascade)();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {conversationId, messageId},
      ];
}
