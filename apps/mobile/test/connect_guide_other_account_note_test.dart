import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_guide_sheet.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';

// Owner request 2026-12-10: a social account can sit in only one account
// set, and the connection page reuses the account the browser is signed in
// to. So when a member connects a channel in account 2 or later, the guide
// says to use another social account and how to switch on each platform's
// page. Account 1 and members without account sets see the guide as before.

const _owner = 'connect-other-account-owner';

const _thai = {
  SocialPlatform.tiktok:
      'ใช้บัญชี TikTok ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าเชื่อมเลือกบัญชีเดิมให้เอง ให้ออกจากระบบ TikTok ในเบราว์เซอร์ก่อน แล้วเชื่อมอีกครั้ง',
  SocialPlatform.youtubeShorts:
      'ใช้บัญชี Google ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้เลือกใช้บัญชีอื่น',
  SocialPlatform.instagramReels:
      'ใช้บัญชี Instagram ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Instagram ในเบราว์เซอร์ก่อน',
  SocialPlatform.facebookReels:
      'เลือกเพจที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าเพจอยู่ใน Facebook อีกบัญชี ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Facebook ในเบราว์เซอร์ก่อน',
  SocialPlatform.threads:
      'ใช้บัญชี Threads ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Threads ในเบราว์เซอร์ก่อน',
};

const _english = {
  SocialPlatform.tiktok:
      'Use a TikTok account that is not connected in your other accounts. If the page picks your other TikTok account by itself, sign out of TikTok in your browser first, then connect again.',
  SocialPlatform.youtubeShorts:
      'Use a Google account that is not connected in your other accounts. If the page shows your other account, choose to use another account.',
  SocialPlatform.instagramReels:
      'Use an Instagram account that is not connected in your other accounts. If the page shows your other account, switch accounts on that page or sign out of Instagram in your browser first.',
  SocialPlatform.facebookReels:
      'Choose a Page that is not connected in your other accounts. If the Page belongs to another Facebook account, switch accounts on that page or sign out of Facebook in your browser first.',
  SocialPlatform.threads:
      'Use a Threads account that is not connected in your other accounts. If the page shows your other account, switch accounts on that page or sign out of Threads in your browser first.',
};

const _vietnameseTikTok =
    'Hãy dùng tài khoản TikTok chưa được kết nối ở các tài khoản khác của bạn. Nếu trang tự chọn tài khoản TikTok kia, hãy đăng xuất TikTok trong trình duyệt trước rồi kết nối lại.';

Finder _note() => find.byKey(const ValueKey('connect-guide-other-account-note'));

Widget _localized(Widget home, {Locale locale = const Locale('th')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: home,
    );

Future<void> _pumpSheet(WidgetTester tester, SocialPlatform platform,
    {required bool anotherAccountSet,
    Locale locale = const Locale('th')}) async {
  await tester.pumpWidget(_localized(
      Scaffold(
        body: ConnectGuideSheet(
          platform: platform,
          returnsAutomatically: true,
          connectsAnotherAccountSet: anotherAccountSet,
        ),
      ),
      locale: locale));
  await tester.pumpAndSettle();
}

const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

SocialAccountSet _set(int number, {SocialConnectionResult? tikTok}) =>
    SocialAccountSet(
      setNumber: number,
      primary: number == 1,
      connections: [
        for (final platform in _platforms)
          platform == 'TIKTOK' && tikTok != null
              ? tikTok
              : SocialConnectionResult(platform: platform, connected: false),
      ],
    );

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  final List<SocialConnectionResult> connections;
  final linkRequests = <String>[];

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    linkRequests.add(platform);
    throw const ApiException('not used by these tests');
  }
}

Future<void> _showConnections(
    WidgetTester tester, List<SocialConnectionResult> connections) async {
  tester.view.physicalSize = const Size(393, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_localized(ConnectionsScreen(
      apiClient: _Api(connections), launchConnectUrl: (_) async => true)));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the guide for YouTube on the shown set; the guide is left open.
Future<void> _openYouTubeGuide(WidgetTester tester) => _tap(tester,
    find.byKey(const ValueKey('profile-platform-connect-YOUTUBE_SHORTS')));

Future<void> _closeGuide(WidgetTester tester) =>
    _tap(tester, find.byKey(const ValueKey('connect-guide-close')));

SocialConnectionList _twoSets() => SocialConnectionList(
      _set(1).connections,
      multiAccountEnabled: true,
      accountSetLimit: 2,
      accountSets: [
        _set(1,
            tikTok: SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              connectionId: 'c1',
              connectionRevision: 'a' * 64,
              displayName: '@shop_one',
              externalAccountId: 'ext-c1',
              connectedAt: DateTime.utc(2026, 12, 1),
            )),
        _set(2),
      ],
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'fake-token'));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  group('the guide sheet', () {
    testWidgets('names the switch for each platform in Thai', (tester) async {
      for (final platform in _thai.keys) {
        await _pumpSheet(tester, platform, anotherAccountSet: true);
        expect(_note(), findsOneWidget, reason: platform.name);
        expect(findDisplayText(_thai[platform]!), findsOneWidget,
            reason: platform.name);
      }
    });

    testWidgets('names the switch for each platform in English',
        (tester) async {
      for (final platform in _thai.keys) {
        await _pumpSheet(tester, platform,
            anotherAccountSet: true, locale: const Locale('en'));
        expect(findDisplayText(_english[platform]!), findsOneWidget,
            reason: platform.name);
      }
    });

    testWidgets('is translated, not English, in Vietnamese', (tester) async {
      await _pumpSheet(tester, SocialPlatform.tiktok,
          anotherAccountSet: true, locale: const Locale('vi'));
      expect(findDisplayText(_vietnameseTikTok), findsOneWidget);
      expect(findDisplayText(_english[SocialPlatform.tiktok]!), findsNothing);
    });

    testWidgets('stays away for the first account and by default',
        (tester) async {
      for (final platform in _thai.keys) {
        await _pumpSheet(tester, platform, anotherAccountSet: false);
        expect(_note(), findsNothing, reason: platform.name);
      }
      // Destinations that cannot be connected yet have no note.
      for (final platform
          in SocialPlatform.values.where((p) => !_thai.containsKey(p))) {
        await _pumpSheet(tester, platform, anotherAccountSet: true);
        expect(_note(), findsNothing, reason: platform.name);
      }
      await tester.pumpWidget(_localized(const Scaffold(
          body: ConnectGuideSheet(
              platform: SocialPlatform.tiktok, returnsAutomatically: true))));
      await tester.pumpAndSettle();
      expect(_note(), findsNothing);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(360, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final platform in _thai.keys) {
        await tester.pumpWidget(_localized(Scaffold(
          body: MediaQuery.withClampedTextScaling(
            minScaleFactor: 1.3,
            maxScaleFactor: 1.3,
            child: ConnectGuideSheet(
                platform: platform,
                returnsAutomatically: true,
                connectsAnotherAccountSet: true),
          ),
        )));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: platform.name);
      }
    });
  });

  group('connect channels', () {
    testWidgets('account 2 shows the note; account 1 does not',
        (tester) async {
      await _showConnections(tester, _twoSets());

      await _openYouTubeGuide(tester);
      expect(find.byKey(const ValueKey('connect-guide-sheet')), findsOneWidget);
      expect(_note(), findsNothing);
      await _closeGuide(tester);

      await _tap(tester,
          find.byKey(const ValueKey('profile-account-set-selector')));
      await _tap(tester, find.byKey(const ValueKey('profile-account-set-2')));

      await _openYouTubeGuide(tester);
      expect(_note(), findsOneWidget);
      expect(findDisplayText(_thai[SocialPlatform.youtubeShorts]!),
          findsOneWidget);
      await _closeGuide(tester);
      expect(tester.takeException(), isNull);
    });

    // Instagram and Facebook ask the account type first (2026-12-16); that
    // sheet carries the same note on account 2.
    testWidgets('Instagram and Facebook carry the note on account 2 only',
        (tester) async {
      final typeNote = find.byKey(
          const ValueKey('connect-account-type-other-account-note'));
      final close =
          find.byKey(const ValueKey('connect-account-type-close'));
      await _showConnections(tester, _twoSets());

      for (final platform in ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
        await _tap(tester,
            find.byKey(ValueKey('profile-platform-connect-$platform')));
        expect(find.byKey(const ValueKey('connect-account-type-sheet')),
            findsOneWidget,
            reason: platform);
        expect(typeNote, findsNothing, reason: platform);
        await _tap(tester, close);
      }

      await _tap(tester,
          find.byKey(const ValueKey('profile-account-set-selector')));
      await _tap(tester, find.byKey(const ValueKey('profile-account-set-2')));

      for (final (platform, social) in [
        ('INSTAGRAM_REELS', SocialPlatform.instagramReels),
        ('FACEBOOK_REELS', SocialPlatform.facebookReels),
      ]) {
        await _tap(tester,
            find.byKey(ValueKey('profile-platform-connect-$platform')));
        expect(typeNote, findsOneWidget, reason: platform);
        expect(
            find.descendant(
                of: typeNote, matching: findDisplayText(_thai[social]!)),
            findsOneWidget,
            reason: platform);
        await _tap(tester, close);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a member without account sets sees the guide as before',
        (tester) async {
      await _showConnections(tester, [
        for (final platform in _platforms)
          SocialConnectionResult(platform: platform, connected: false),
      ]);
      await _openYouTubeGuide(tester);
      expect(find.byKey(const ValueKey('connect-guide-sheet')), findsOneWidget);
      expect(_note(), findsNothing);
      await _closeGuide(tester);
    });
  });
}
