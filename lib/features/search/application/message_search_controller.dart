import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/search_models.dart';
import '../domain/search_query_parser.dart';
import 'search_providers.dart';

const searchPageSize = 30;
const _keep = Object();

class SearchState {
  const SearchState({
    this.text = '',
    this.filters = const SearchFilters(),
    this.hits = const [],
    this.terms = const [],
    this.hasMore = false,
    this.loading = false,
    this.loadingMore = false,
    this.searched = false,
    this.error,
    this.cursor,
  });

  final String text;
  final SearchFilters filters;
  final List<SearchHit> hits;
  final List<String> terms;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final bool searched;
  final String? error;
  final int? cursor;

  bool get hasQuery => text.trim().isNotEmpty || !filters.isEmpty;

  SearchState copyWith({
    String? text,
    SearchFilters? filters,
    List<SearchHit>? hits,
    List<String>? terms,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    bool? searched,
    Object? error = _keep,
    Object? cursor = _keep,
  }) {
    return SearchState(
      text: text ?? this.text,
      filters: filters ?? this.filters,
      hits: hits ?? this.hits,
      terms: terms ?? this.terms,
      hasMore: hasMore ?? this.hasMore,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      searched: searched ?? this.searched,
      error: identical(error, _keep) ? this.error : error as String?,
      cursor: identical(cursor, _keep) ? this.cursor : cursor as int?,
    );
  }
}

final messageSearchProvider =
    NotifierProvider.autoDispose.family<MessageSearchController, SearchState, int?>(
  MessageSearchController.new,
);

class MessageSearchController extends AutoDisposeFamilyNotifier<SearchState, int?> {
  Timer? _timer;
  int _request = 0;
  bool _disposed = false;

  @override
  SearchState build(int? conversationId) {
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
    });
    return SearchState(filters: SearchFilters(conversationId: conversationId));
  }

  void setText(String text) {
    state = state.copyWith(text: text);
    _timer?.cancel();
    if (!state.hasQuery) {
      _reset();
      return;
    }
    _timer = Timer(ref.read(searchDebounceProvider), _run);
  }

  void setFilters(SearchFilters filters) {
    state = state.copyWith(filters: filters);
    _timer?.cancel();
    if (!state.hasQuery) {
      _reset();
      return;
    }
    _run();
  }

  Future<void> retry() {
    _timer?.cancel();
    return _run();
  }

  Future<void> loadMore() async {
    final current = state;
    final cursor = current.cursor;
    if (!current.hasMore || current.loading || current.loadingMore || cursor == null) return;

    final request = _request;
    state = current.copyWith(loadingMore: true);
    try {
      final page = await ref.read(searchRepositoryProvider).search(
            current.text,
            current.filters,
            beforeId: cursor,
            limit: searchPageSize,
          );
      if (_stale(request)) return;
      state = state.copyWith(
        hits: [...state.hits, ...page.hits],
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        loadingMore: false,
      );
    } catch (_) {
      if (!_stale(request)) state = state.copyWith(loadingMore: false);
    }
  }

  Future<void> _run() async {
    final request = ++_request;
    final text = state.text;
    final filters = state.filters;
    if (!state.hasQuery) {
      _reset();
      return;
    }

    state = state.copyWith(loading: true, loadingMore: false, error: null);
    try {
      final page = await ref.read(searchRepositoryProvider).search(text, filters, limit: searchPageSize);
      if (_stale(request)) return;
      state = state.copyWith(
        hits: page.hits,
        terms: parseSearchText(text).highlightTerms,
        hasMore: page.hasMore,
        cursor: page.nextCursor,
        loading: false,
        searched: true,
        error: null,
      );
    } catch (_) {
      if (_stale(request)) return;
      state = state.copyWith(loading: false, searched: true, error: 'Search failed. Please try again.');
    }
  }

  void _reset() {
    _request++;
    state = SearchState(text: state.text, filters: state.filters);
  }

  bool _stale(int request) => _disposed || request != _request;
}
