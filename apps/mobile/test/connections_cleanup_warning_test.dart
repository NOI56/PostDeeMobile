import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

// Automatic account-set cleanup: a standing warning shows on Connect channels
// even for members whose warning push never arrived (notifications off).
const _connections = [
  SocialConnectionResult(platform: 'TIKTOK', connected: true, displayName: 'Shop'),
];

class _Api extends PostDeeApiClient {
  _Api(this.warnings);

  final List<SocialAccountSetCleanupWarning> warnings;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      SocialConnectionList(_connections, cleanupWarnings: warnings);

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

Widget _app(_Api api, Locale locale) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    home: ConnectionsScreen(apiClient: api, launchConnectUrl: (_) async => true),
  );
}

final _deleteAfter = DateTime.utc(2026, 11, 26, 12);

final _warnings = [
  SocialAccountSetCleanupWarning(
      setNumber: 1,
      reason: SocialAccountSetCleanupReason.inactive,
      deleteAfter: _deleteAfter),
  SocialAccountSetCleanupWarning(
      setNumber: 2,
      reason: SocialAccountSetCleanupReason.inactive,
      deleteAfter: _deleteAfter),
  SocialAccountSetCleanupWarning(
      setNumber: 3,
      reason: SocialAccountSetCleanupReason.connectionsUnhealthy,
      deleteAfter: _deleteAfter),
];

Finder _warning(int index) =>
    find.byKey(ValueKey('connections-cleanup-warning-$index'));

String _textOf(WidgetTester tester, Finder notice) => tester
    .widgetList<Text>(find.descendant(of: notice, matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join(' ');

// Customer text names categories, never the services behind them.
final _providerNames = RegExp(
    r'postproxy|postpeer|repliz|gemini|openai|revenuecat|firebase|render|cloudflare',
    caseSensitive: false);

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('shows no warning when the API sends none', (tester) async {
    await tester.pumpWidget(_app(_Api(const []), const Locale('th')));
    await tester.pumpAndSettle();
    expect(_warning(0), findsNothing);
  });

  for (final (code, inactive, unhealthy) in [
    ('th', 'เพราะไม่ได้ใช้ PostDee มาสักพัก', 'ช่องทางใน บัญชี 3 หลุดการเชื่อมต่อ'),
    ('en', "because PostDee wasn't used for a while", 'Channels in Account 3 lost their connection'),
    ('vi', 'vì PostDee không được dùng một thời gian', 'Các kênh trong Tài khoản 3 đã mất kết nối'),
    ('tl', 'dahil matagal nang hindi nagamit ang PostDee', 'Nawalan ng koneksyon ang mga channel sa Account 3'),
  ]) {
    testWidgets('shows the standing warnings once each in $code',
        (tester) async {
      await tester.pumpWidget(_app(_Api(_warnings), Locale(code)));
      await tester.pumpAndSettle();
      // The inactive-account warning covers every set: one line for sets 1-2.
      expect(_warning(0), findsOneWidget);
      expect(_warning(1), findsOneWidget);
      expect(_warning(2), findsNothing);
      final first = _textOf(tester, _warning(0));
      final second = _textOf(tester, _warning(1));
      expect(first, contains(inactive));
      expect(second, contains(unhealthy));
      expect('$first $second', isNot(matches(_providerNames)));
      // Translated, not left in English.
      if (code == 'vi' || code == 'tl') {
        expect(first, isNot(contains('Your connected channels')));
      }
    });
  }
}
