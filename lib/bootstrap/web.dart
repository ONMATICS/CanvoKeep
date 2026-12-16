import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

import '../app/app.dart';
import '../app/web_initial_location.dart';

Future<void> main() async {
  final appPath = appRoutePath(
    Uri.parse(web.document.baseURI).path,
    web.window.location.pathname,
  );
  webInitialLocation = appPath + web.window.location.search;
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  PaintingBinding.instance.imageCache
    ..maximumSize = 150
    ..maximumSizeBytes = 48 << 20;
  runApp(const App());
}
