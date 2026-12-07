import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/appearance/presentation/conversation_customize_screen.dart';
import '../features/bookmarks/presentation/bookmarks_screen.dart';
import '../features/chats/presentation/chats_screen.dart';
import '../features/conversation/presentation/conversation_screen.dart';
import '../features/gallery/domain/gallery_models.dart';
import '../features/gallery/presentation/media_gallery_screen.dart';
import '../features/info/presentation/conversation_info_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/security/application/app_lock_controller.dart';
import '../features/security/application/app_lock_router.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    refreshListenable: AppLockRefreshListenable(ref),
    redirect: (context, state) {
      final lock = appLockRedirect(ref.read(appLockControllerProvider), state);
      if (lock != null) return lock;
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const ChatsScreen(),
        routes: [
          GoRoute(
            path: 'chat/:id',
            builder: (context, state) => ConversationScreen(
              conversationId:
                  int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
              focusMessageId: int.tryParse(
                state.uri.queryParameters['m'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: 'chat/:id/info',
            builder: (context, state) => ConversationInfoScreen(
              conversationId:
                  int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
          GoRoute(
            path: 'chat/:id/customize',
            builder: (context, state) => ConversationCustomizeScreen(
              conversationId:
                  int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
          GoRoute(
            path: 'media',
            builder: (context, state) => MediaGalleryScreen(
              conversationId:
                  int.tryParse(state.uri.queryParameters['c'] ?? '') ?? -1,
              initialCategory: GalleryCategory.byName(
                state.uri.queryParameters['cat'],
              ),
              returnResult: state.uri.queryParameters['r'] == '1',
            ),
          ),
          GoRoute(
            path: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: 'search',
            builder: (context, state) => SearchScreen(
              conversationId: int.tryParse(
                state.uri.queryParameters['c'] ?? '',
              ),
              returnResult: state.uri.queryParameters['r'] == '1',
            ),
          ),
          GoRoute(
            path: 'bookmarks',
            builder: (context, state) => BookmarksScreen(
              conversationId: int.tryParse(
                state.uri.queryParameters['c'] ?? '',
              ),
              returnResult: state.uri.queryParameters['r'] == '1',
            ),
          ),
          ...appLockRoutes,
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
