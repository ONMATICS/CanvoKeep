import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/appearance/presentation/conversation_customize_screen.dart';
import '../features/bookmarks/presentation/bookmarks_screen.dart';
import '../features/chats/presentation/chats_screen.dart';
import '../features/conversation/presentation/conversation_screen.dart';
import '../features/info/presentation/conversation_info_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'web_initial_location.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final initialLocation = webInitialLocation ?? '/';
  var initialRedirect = initialLocation == '/' ? null : initialLocation;
  final router = GoRouter(
    initialLocation: initialLocation,
    overridePlatformDefaultLocation: true,
    redirect: (context, state) {
      final redirect = initialRedirect;
      initialRedirect = null;
      if (redirect != null && state.uri.path == '/') {
        return redirect;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const ChatsScreen()),
      GoRoute(
        path: '/chat/:id',
        builder: (context, state) => ConversationScreen(
          conversationId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
          focusMessageId: int.tryParse(state.uri.queryParameters['m'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/chat/:id/info',
        builder: (context, state) => ConversationInfoScreen(
          conversationId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
        ),
      ),
      GoRoute(
        path: '/chat/:id/customize',
        builder: (context, state) => ConversationCustomizeScreen(
          conversationId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => SearchScreen(
          conversationId: int.tryParse(state.uri.queryParameters['c'] ?? ''),
          returnResult: state.uri.queryParameters['r'] == '1',
        ),
      ),
      GoRoute(
        path: '/bookmarks',
        builder: (context, state) => BookmarksScreen(
          conversationId: int.tryParse(state.uri.queryParameters['c'] ?? ''),
          returnResult: state.uri.queryParameters['r'] == '1',
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
