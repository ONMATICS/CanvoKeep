import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/repositories/media_gallery_repository.dart';
import '../domain/gallery_models.dart';

const galleryPageSize = 60;

typedef GalleryKey = ({int conversationId, GalleryCategory category});

final mediaGalleryRepositoryProvider = Provider<MediaGalleryRepository>(
  (ref) => MediaGalleryRepository(ref.watch(appDatabaseProvider)),
);

final galleryCountsProvider = FutureProvider.autoDispose
    .family<Map<GalleryCategory, int>, int>(
      (ref, conversationId) =>
          ref.watch(mediaGalleryRepositoryProvider).counts(conversationId),
    );

class GalleryState {
  const GalleryState({
    required this.items,
    required this.hasMore,
    this.cursor,
    this.loadingMore = false,
    this.loadingMoreFailed = false,
  });

  final List<GalleryItem> items;
  final bool hasMore;
  final GalleryCursor? cursor;
  final bool loadingMore;
  final bool loadingMoreFailed;

  GalleryState copyWith({
    List<GalleryItem>? items,
    bool? hasMore,
    GalleryCursor? cursor,
    bool? loadingMore,
    bool? loadingMoreFailed,
  }) {
    return GalleryState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      cursor: cursor ?? this.cursor,
      loadingMore: loadingMore ?? this.loadingMore,
      loadingMoreFailed: loadingMoreFailed ?? this.loadingMoreFailed,
    );
  }
}

final galleryControllerProvider = AsyncNotifierProvider.autoDispose
    .family<GalleryController, GalleryState, GalleryKey>(GalleryController.new);

class GalleryController
    extends AutoDisposeFamilyAsyncNotifier<GalleryState, GalleryKey> {
  bool _disposed = false;

  @override
  Future<GalleryState> build(GalleryKey key) async {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    final page = await ref
        .read(mediaGalleryRepositoryProvider)
        .page(key.conversationId, key.category, limit: galleryPageSize);
    return GalleryState(
      items: page.items,
      hasMore: page.hasMore,
      cursor: page.cursor,
    );
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null ||
        !current.hasMore ||
        current.loadingMore ||
        current.cursor == null) {
      return;
    }

    state = AsyncData(
      current.copyWith(loadingMore: true, loadingMoreFailed: false),
    );
    try {
      final page = await ref
          .read(mediaGalleryRepositoryProvider)
          .page(
            arg.conversationId,
            arg.category,
            before: current.cursor,
            limit: galleryPageSize,
          );
      if (_disposed) return;
      state = AsyncData(
        GalleryState(
          items: [...current.items, ...page.items],
          hasMore: page.hasMore,
          cursor: page.cursor ?? current.cursor,
        ),
      );
    } catch (_) {
      if (!_disposed) {
        state = AsyncData(
          current.copyWith(loadingMore: false, loadingMoreFailed: true),
        );
      }
    }
  }
}
