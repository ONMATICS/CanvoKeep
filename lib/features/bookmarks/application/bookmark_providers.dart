import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/bookmark_repository.dart';
import '../domain/bookmark_models.dart';

const bookmarkPageSize = 50;

final bookmarkRepositoryProvider = Provider<BookmarkRepository>(
  (ref) => BookmarkRepository(ref.watch(appDatabaseProvider)),
);

final bookmarkedIdsProvider = StreamProvider.autoDispose.family<Set<int>, int>(
  (ref, conversationId) => ref.watch(bookmarkRepositoryProvider).watchIds(conversationId),
);

class BookmarksQuery {
  const BookmarksQuery({this.text = '', this.limit = bookmarkPageSize});

  final String text;
  final int limit;
}

class BookmarksQueryNotifier extends AutoDisposeFamilyNotifier<BookmarksQuery, int?> {
  @override
  BookmarksQuery build(int? conversationId) => const BookmarksQuery();

  void setText(String text) => state = BookmarksQuery(text: text);

  void showMore() => state = BookmarksQuery(text: state.text, limit: state.limit + bookmarkPageSize);
}

final bookmarksQueryProvider =
    NotifierProvider.autoDispose.family<BookmarksQueryNotifier, BookmarksQuery, int?>(
  BookmarksQueryNotifier.new,
);

final bookmarkListProvider = StreamProvider.autoDispose.family<List<BookmarkItem>, int?>(
  (ref, conversationId) {
    final query = ref.watch(bookmarksQueryProvider(conversationId));
    return ref.watch(bookmarkRepositoryProvider).watchList(
          query: query.text,
          conversationId: conversationId,
          limit: query.limit,
        );
  },
);
