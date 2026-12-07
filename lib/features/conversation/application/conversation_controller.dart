import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/message_navigation_repository.dart';
import '../../search/application/search_providers.dart';
import '../domain/chat_message.dart';
import 'conversation_providers.dart';
import 'conversation_view.dart';

const messagePageSize = 50;
const latestThreshold = 60;

final conversationControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationController, ConversationView, int>(
      ConversationController.new,
    );

class ConversationController
    extends AutoDisposeFamilyAsyncNotifier<ConversationView, int> {
  bool _disposed = false;

  @override
  Future<ConversationView> build(int conversationId) {
    ref.onDispose(() => _disposed = true);
    return _loadInitial(generation: 0);
  }

  Future<ConversationView> _loadInitial({
    required int generation,
    bool forceLatest = false,
  }) async {
    if (!forceLatest) {
      final anchorId = await ref
          .read(readingPositionRepositoryProvider)
          .lastReadMessageId(arg);
      if (anchorId != null) {
        final window = await ref
            .read(messageRepositoryProvider)
            .windowAround(arg, anchorId);
        if (window != null && window.newer.items.length > latestThreshold) {
          return _anchoredView(window, generation);
        }
      }
    }
    return _latestView(generation);
  }

  Future<ConversationView> _latestView(int generation) async {
    final page = await ref
        .read(messageRepositoryProvider)
        .latest(arg, limit: messagePageSize);
    final rows = MessageRow.build(page.items, page.boundary);
    return ConversationView(
      rows: rows,
      centerIndex: rows.length,
      anchored: false,
      hasOlder: page.hasMore,
      hasNewer: false,
      generation: generation,
    );
  }

  ConversationView _anchoredView(
    MessageWindow window,
    int generation, {
    double anchorFraction = 0.0,
  }) {
    final olderRows = MessageRow.build(
      window.older.items,
      window.older.boundary,
    );
    final previous = window.older.items.isEmpty
        ? null
        : window.older.items.last;
    final forwardRows = MessageRow.build([
      window.anchor,
      ...window.newer.items,
    ], previous);
    return ConversationView(
      rows: [...olderRows, ...forwardRows],
      centerIndex: olderRows.length,
      anchored: true,
      hasOlder: window.older.hasMore,
      hasNewer: window.newer.hasMore,
      generation: generation,
      anchorFraction: anchorFraction,
    );
  }

  Future<void> loadOlder() async {
    final current = state.valueOrNull;
    if (current == null ||
        !current.hasOlder ||
        current.loadingOlder ||
        current.rows.isEmpty) {
      return;
    }

    state = AsyncData(current.copyWith(loadingOlder: true));
    try {
      final page = await ref
          .read(messageRepositoryProvider)
          .pageBefore(
            arg,
            current.rows.first.message.cursor,
            limit: messagePageSize,
          );
      final latest = state.valueOrNull;
      if (_disposed ||
          latest == null ||
          latest.generation != current.generation) {
        return;
      }

      final newRows = MessageRow.build(page.items, page.boundary);
      final fixedFirst = page.items.isEmpty
          ? latest.rows.first
          : MessageRow.of(latest.rows.first.message, page.items.last);
      state = AsyncData(
        latest.copyWith(
          rows: [...newRows, fixedFirst, ...latest.rows.skip(1)],
          centerIndex: latest.centerIndex + newRows.length,
          hasOlder: page.hasMore,
          loadingOlder: false,
        ),
      );
    } catch (_) {
      _clearLoading(older: true);
    }
  }

  Future<void> loadNewer() async {
    final current = state.valueOrNull;
    if (current == null ||
        !current.hasNewer ||
        current.loadingNewer ||
        current.rows.isEmpty) {
      return;
    }

    state = AsyncData(current.copyWith(loadingNewer: true));
    try {
      final page = await ref
          .read(messageRepositoryProvider)
          .pageAfter(
            arg,
            current.rows.last.message.cursor,
            limit: messagePageSize,
          );
      final latest = state.valueOrNull;
      if (_disposed ||
          latest == null ||
          latest.generation != current.generation) {
        return;
      }

      final newRows = MessageRow.build(page.items, latest.rows.last.message);
      state = AsyncData(
        latest.copyWith(
          rows: [...latest.rows, ...newRows],
          hasNewer: page.hasMore,
          loadingNewer: false,
        ),
      );
    } catch (_) {
      _clearLoading(older: false);
    }
  }

  Future<bool> jumpToMessage(int messageId) async {
    final window = await ref
        .read(messageRepositoryProvider)
        .windowAround(arg, messageId);
    if (_disposed || window == null) return false;
    final generation = (state.valueOrNull?.generation ?? 0) + 1;
    state = AsyncData(_anchoredView(window, generation, anchorFraction: 0.25));
    return true;
  }

  Future<DateLookup> jumpToDate(DateTime day) async {
    final lookup = await ref
        .read(messageNavigationRepositoryProvider)
        .lookup(arg, day);
    final id = lookup.messageId;
    if (id != null) await jumpToMessage(id);
    return lookup;
  }

  Future<void> jumpToLatest() async {
    final current = state.valueOrNull;
    if (current == null) return;
    final view = await _loadInitial(
      generation: current.generation + 1,
      forceLatest: true,
    );
    if (_disposed) return;
    state = AsyncData(view);
  }

  void _clearLoading({required bool older}) {
    if (_disposed) return;
    final latest = state.valueOrNull;
    if (latest == null) return;
    state = AsyncData(
      older
          ? latest.copyWith(loadingOlder: false)
          : latest.copyWith(loadingNewer: false),
    );
  }
}
