import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/notifications/admin_console_link.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  group('adminConsoleUri', () {
    test('adds /admin to the API base URL with or without a trailing slash', () {
      for (final base in ['https://api.example.com', 'https://api.example.com/']) {
        expect(adminConsoleUri(base).toString(), 'https://api.example.com/admin', reason: base);
      }
      expect(adminConsoleUri('http://10.0.2.2:4000').toString(), 'http://10.0.2.2:4000/admin');
    });

    test('keeps a base path and drops a query or fragment', () {
      for (final base in ['https://example.com/api', 'https://example.com/api/', 'https://example.com/api/?x=1#top']) {
        expect(adminConsoleUri(base).toString(), 'https://example.com/api/admin', reason: base);
      }
    });

    test('gives no address for a base URL that is not a web address', () {
      for (final base in ['', 'not a url', 'ftp://example.com', '/relative', 'mailto:team@example.com']) {
        expect(adminConsoleUri(base), isNull, reason: base);
      }
    });
  });

  group('openAdminConsole', () {
    test('opens the admin console outside the app', () async {
      final opened = <(Uri, LaunchMode)>[];
      final result = await openAdminConsole(
        apiBaseUrl: 'https://api.example.com/',
        launch: (uri, mode) async {
          opened.add((uri, mode));
          return true;
        },
      );
      expect(result, isTrue);
      expect(opened, [(Uri.parse('https://api.example.com/admin'), LaunchMode.externalApplication)]);
    });

    test('fails quietly when the page cannot be opened', () async {
      expect(await openAdminConsole(apiBaseUrl: 'https://api.example.com', launch: (_, __) async => false), isFalse);
      expect(
          await openAdminConsole(
              apiBaseUrl: 'https://api.example.com', launch: (_, __) async => throw StateError('no browser')),
          isFalse);
      var launches = 0;
      expect(
          await openAdminConsole(
              apiBaseUrl: 'not a url',
              launch: (_, __) async {
                launches += 1;
                return true;
              }),
          isFalse);
      expect(launches, 0);
    });
  });
}
