import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:chat_archive/features/security/application/app_lock_controller.dart';
import 'package:chat_archive/features/security/application/app_lock_router.dart';
import 'package:chat_archive/features/security/presentation/lock_screen.dart';

import 'support/fakes.dart';

/// Router built the same way the production integration builds it.
final _testRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    refreshListenable: AppLockRefreshListenable(ref),
    redirect: (context, state) =>
        appLockRedirect(ref.read(appLockControllerProvider), state),
    routes: <RouteBase>[
      GoRoute(path: '/', builder: (_, __) => const Text('home')),
      GoRoute(
        path: '/chats/:id',
        builder: (_, state) => Text('chat ${state.pathParameters['id']}'),
      ),
      ...appLockRoutes,
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

void main() {
  group('computeLockRedirect', () {
    test('closed gate sends any location to /lock with the original in from',
        () {
      final result = computeLockRedirect(
        gateClosed: true,
        location: Uri.parse('/chats/42?x=1'),
      );
      final uri = Uri.parse(result!);
      expect(uri.path, '/lock');
      expect(uri.queryParameters['from'], '/chats/42?x=1');
    });

    test('closed gate covers settings, search, bookmarks and pin routes', () {
      for (final path in ['/', '/search', '/bookmarks', '/settings', '/security/pin']) {
        final result = computeLockRedirect(
          gateClosed: true,
          location: Uri.parse(path),
        );
        expect(Uri.parse(result!).path, '/lock', reason: path);
      }
    });

    test('closed gate leaves /lock alone (no redirect loop)', () {
      expect(
        computeLockRedirect(
          gateClosed: true,
          location: Uri.parse('/lock?from=%2Fchats%2F1'),
        ),
        isNull,
      );
    });

    test('open gate does not redirect normal locations', () {
      expect(
        computeLockRedirect(gateClosed: false, location: Uri.parse('/chats/1')),
        isNull,
      );
    });

    test('open gate restores the previous location from /lock', () {
      expect(
        computeLockRedirect(
          gateClosed: false,
          location: Uri(path: '/lock', queryParameters: {'from': '/chats/7'}),
        ),
        '/chats/7',
      );
      expect(
        computeLockRedirect(gateClosed: false, location: Uri.parse('/lock')),
        '/',
      );
    });

    test('from values that are external or loop back are ignored', () {
      for (final bad in [
        'https://evil.example/x',
        '//evil.example',
        'chats/1',
        '/lock',
        '/lock?from=/chats/1',
        '',
      ]) {
        expect(sanitizeFrom(bad), isNull, reason: bad);
      }
      expect(sanitizeFrom('/chats/1?x=2'), '/chats/1?x=2');
    });
  });

  group('router + gate integration', () {
    testWidgets('deep link while locked is held at /lock, then restored',
        (tester) async {
      final h = Harness();
      addTearDown(h.dispose);
      await tester.runAsync(() => h.enableWithPin());
      h.controller.lockNow();

      final router = h.container.read(_testRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) =>
                AppLockGate(child: child ?? const SizedBox.shrink()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      String currentPath() =>
          router.routeInformationProvider.value.uri.path;

      expect(currentPath(), '/lock');
      expect(find.byType(LockScreen), findsOneWidget);

      // A notification / deep link tries to open a conversation.
      router.go('/chats/42');
      await tester.pumpAndSettle();
      expect(currentPath(), '/lock');
      expect(find.byType(LockScreen), findsOneWidget);

      // Unlock with the real PIN check.
      await tester.runAsync(() => h.controller.verifyPin(kTestPin));
      await tester.pumpAndSettle();

      expect(find.byType(LockScreen), findsNothing);
      expect(currentPath(), '/chats/42');
      expect(find.text('chat 42'), findsOneWidget);
    });

    testWidgets('manual lock returns to the same screen after unlocking',
        (tester) async {
      final h = Harness();
      addTearDown(h.dispose);
      await tester.runAsync(() => h.enableWithPin());

      final router = h.container.read(_testRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) =>
                AppLockGate(child: child ?? const SizedBox.shrink()),
          ),
        ),
      );
      router.go('/chats/9');
      await tester.pumpAndSettle();
      expect(find.text('chat 9'), findsOneWidget);

      h.controller.lockNow();
      await tester.pumpAndSettle();
      expect(find.byType(LockScreen), findsOneWidget);

      await tester.runAsync(() => h.controller.verifyPin(kTestPin));
      await tester.pumpAndSettle();
      expect(find.byType(LockScreen), findsNothing);
      expect(find.text('chat 9'), findsOneWidget);
    });

    testWidgets('lock screen is shown before init completes (fail closed)',
        (tester) async {
      final h = Harness(); // initialize() deliberately not called
      addTearDown(h.dispose);
      final router = h.container.read(_testRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) =>
                AppLockGate(child: child ?? const SizedBox.shrink()),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(LockScreen), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/lock');
    });
  });
}
