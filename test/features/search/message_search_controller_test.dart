import 'package:chat_archive/app/providers.dart';
import 'package:chat_archive/data/db/enums.dart';
import 'package:chat_archive/data/repositories/search_repository.dart';
import 'package:chat_archive/features/import/domain/import_models.dart';
import 'package:chat_archive/features/search/application/message_search_controller.dart';
import 'package:chat_archive/features/search/application/search_providers.dart';
import 'package:chat_archive/features/search/domain/search_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/seed.dart';
import '../../support/test_env.dart';

class ScriptedSearchRepository extends SearchRepository {
  ScriptedSearchRepository(super.db);

  int calls = 0;
  bool failing = false;
  List<Duration> delays = [];

  @override
  Future<SearchPage> search(
    String text,
    SearchFilters filters, {
    int? beforeId,
    int limit = 30,
  }) async {
    final index = calls++;
    if (index < delays.length) await Future<void>.delayed(delays[index]);
    if (failing) throw StateError('database busy');
    return super.search(text, filters, beforeId: beforeId, limit: limit);
  }
}

void main() {
  late TestEnv env;
  late ScriptedSearchRepository repository;
  late ProviderContainer container;
  late int conversation;

  setUp(() async {
    env = TestEnv.create();
    repository = ScriptedSearchRepository(env.db);
    conversation = await seedRows(
      env,
      (_) => [
        for (var i = 0; i < 70; i++)
          ImportRow(
            seq: i,
            sentAt: DateTime.utc(2026, 3, 1).add(Duration(minutes: i)),
            kind: MessageKind.text,
            body: i < 65 ? 'hello number $i' : 'other $i',
            sender: i.isEven ? 'A' : 'B',
          ),
      ],
      name: 'Chat',
    );
    container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(env.db),
      searchRepositoryProvider.overrideWithValue(repository),
      searchDebounceProvider.overrideWithValue(const Duration(milliseconds: 20)),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await env.dispose();
  });

  MessageSearchController open([int? scope]) {
    final provider = messageSearchProvider(scope);
    container.listen(provider, (_, __) {});
    return container.read(provider.notifier);
  }

  SearchState state([int? scope]) => container.read(messageSearchProvider(scope));

  Future<void> settle([int ms = 120]) => Future<void>.delayed(Duration(milliseconds: ms));

  test('starts idle', () {
    open();

    expect(state().hasQuery, isFalse);
    expect(state().hits, isEmpty);
    expect(state().searched, isFalse);
  });

  test('a scoped search starts with its conversation filter', () {
    open(conversation);

    expect(state(conversation).filters.conversationId, conversation);
  });

  test('debounces rapid typing into a single search', () async {
    final controller = open();

    controller
      ..setText('h')
      ..setText('he')
      ..setText('hel')
      ..setText('hello');
    await settle();

    expect(repository.calls, 1);
    expect(state().hits, hasLength(30));
    expect(state().hasMore, isTrue);
    expect(state().searched, isTrue);
    expect(state().terms, ['hello']);
  });

  test('loadMore appends pages until the end', () async {
    final controller = open();
    controller.setText('hello');
    await settle();

    await controller.loadMore();
    expect(state().hits, hasLength(60));
    expect(state().hasMore, isTrue);

    await controller.loadMore();
    expect(state().hits, hasLength(65));
    expect(state().hasMore, isFalse);
    expect(state().hits.map((h) => h.messageId).toSet(), hasLength(65));

    await controller.loadMore();
    expect(state().hits, hasLength(65));
  });

  test('changing filters searches again immediately', () async {
    final controller = open();
    controller.setText('hello');
    await settle();

    controller.setFilters(SearchFilters(conversationId: conversation, sender: 'A'));
    await settle(60);

    expect(state().hits.every((h) => h.sender == 'A'), isTrue);
    expect(state().hits.length, 30);
  });

  test('clearing text and filters returns to idle', () async {
    final controller = open();
    controller.setText('hello');
    await settle();
    expect(state().hits, isNotEmpty);

    controller.setText('');
    await settle(60);

    expect(state().hits, isEmpty);
    expect(state().searched, isFalse);
    expect(state().loading, isFalse);
  });

  test('a filter alone is enough to search', () async {
    final controller = open();

    controller.setFilters(SearchFilters(conversationId: conversation, sender: 'B'));
    await settle(60);

    expect(state().hits, isNotEmpty);
    expect(state().searched, isTrue);
  });

  test('no results is a normal state, not an error', () async {
    final controller = open();

    controller.setText('zzzzzz');
    await settle();

    expect(state().searched, isTrue);
    expect(state().hits, isEmpty);
    expect(state().error, isNull);
  });

  test('failures surface an error that can be retried', () async {
    final controller = open();
    repository.failing = true;

    controller.setText('hello');
    await settle();
    expect(state().error, isNotNull);
    expect(state().loading, isFalse);

    repository.failing = false;
    await controller.retry();

    expect(state().error, isNull);
    expect(state().hits, isNotEmpty);
  });

  test('a slow earlier search cannot overwrite a newer one', () async {
    final controller = open();
    repository.delays = [const Duration(milliseconds: 150)];

    controller.setText('hello');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    controller.setText('other');
    await settle(300);

    expect(state().terms, ['other']);
    expect(state().hits.every((h) => h.body.startsWith('other')), isTrue);
  });
}
