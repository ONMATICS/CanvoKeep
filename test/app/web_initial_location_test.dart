import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/web_initial_location.dart';

void main() {
  test('removes the GitHub Pages base path from an initial app route', () {
    expect(appRoutePath('/CanvoKeep/', '/CanvoKeep/chat/12'), '/chat/12');
  });

  test('maps the base path itself to the app root', () {
    expect(appRoutePath('/CanvoKeep/', '/CanvoKeep/'), '/');
  });

  test('does not strip a non-matching path', () {
    expect(
      appRoutePath('/CanvoKeep/', '/CanvoKeepElsewhere/chat/12'),
      '/CanvoKeepElsewhere/chat/12',
    );
  });

  test('keeps paths unchanged when hosted at the domain root', () {
    expect(appRoutePath('/', '/chat/12'), '/chat/12');
  });
}
