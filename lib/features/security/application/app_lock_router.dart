import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../presentation/lock_screen.dart';
import '../presentation/pin_flow_screen.dart';
import 'app_lock_controller.dart';

const String kLockRoutePath = '/lock';
const String kPinFlowRoutePath = '/security/pin';

/// Pure redirect rule, easy to unit test.
///
/// * Gate closed: every location (cold start, deep link, notification tap,
///   in-app navigation) is redirected to `/lock?from=<original>`.
/// * Gate open on `/lock`: go to `from` (validated) or `/`.
String? computeLockRedirect({
  required bool gateClosed,
  required Uri location,
}) {
  final atLock = location.path == kLockRoutePath;
  if (gateClosed) {
    if (atLock) return null;
    return Uri(
      path: kLockRoutePath,
      queryParameters: <String, String>{'from': location.toString()},
    ).toString();
  }
  if (atLock) {
    return sanitizeFrom(location.queryParameters['from']) ?? '/';
  }
  return null;
}

/// Accepts only in-app absolute paths. Rejects external URLs, scheme-relative
/// `//host` values and anything that points back at the lock route.
String? sanitizeFrom(String? raw) {
  if (raw == null || raw.isEmpty || !raw.startsWith('/')) return null;
  if (raw.startsWith('//')) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (uri.path == kLockRoutePath) return null;
  return raw;
}

/// Convenience for the top-level `redirect:` of your existing GoRouter.
String? appLockRedirect(AppLockState state, GoRouterState routerState) {
  return computeLockRedirect(
    gateClosed: state.gateClosed,
    location: routerState.uri,
  );
}

/// Re-evaluates GoRouter redirects whenever the gate opens or closes.
class AppLockRefreshListenable extends ChangeNotifier {
  AppLockRefreshListenable(Ref ref) {
    final subscription = ref.listen<bool>(
      appLockControllerProvider.select((s) => s.gateClosed),
      (previous, next) => notifyListeners(),
    );
    ref.onDispose(() {
      subscription.close();
      dispose();
    });
  }
}

/// Routes to add to the existing GoRouter `routes:` list.
final List<RouteBase> appLockRoutes = <RouteBase>[
  GoRoute(
    path: kLockRoutePath,
    name: 'lock',
    // Blank placeholder. The real lock UI is drawn by AppLockGate above the
    // Navigator, so it also covers dialogs and sheets that were open.
    builder: (context, state) => const Scaffold(body: SizedBox.expand()),
  ),
  GoRoute(
    path: kPinFlowRoutePath,
    name: 'pin-flow',
    builder: (context, state) => PinFlowScreen(
      mode: PinFlowMode.parse(state.uri.queryParameters['mode']),
    ),
  ),
];

/// Wrap the router child with this in `MaterialApp.router(builder: ...)`.
///
/// It owns the ONLY lifecycle observer for app lock and draws the lock screen
/// above the whole Navigator while the gate is closed.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(appLockControllerProvider.notifier).handleLifecycle(state);
  }

  @override
  Widget build(BuildContext context) {
    final closed = ref.watch(
      appLockControllerProvider.select((s) => s.gateClosed),
    );
    return Stack(
      textDirection: Directionality.of(context),
      children: <Widget>[
        // Content stays mounted (so the previous screen is restored after
        // unlocking) but is hidden from accessibility services and animations
        // while the gate is closed.
        Positioned.fill(
          child: ExcludeSemantics(
            excluding: closed,
            child: TickerMode(enabled: !closed, child: widget.child),
          ),
        ),
        if (closed) const Positioned.fill(child: LockScreen()),
      ],
    );
  }
}
