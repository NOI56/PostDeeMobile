import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/paid_plan_platforms.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The Starter card says what paying adds beyond credits (2026-12-03): the
// channels the free plan cannot reach, post stats while the server offers
// them, and the paid Store link themes. Pro and Business include Starter.

const _channelsTh =
    'โพสต์ได้ทุกช่องทาง รวม Instagram Reels, Facebook Reels, Threads';
const _statsTh = 'สถิติโพสต์: ยอดวิว ไลก์ คอมเมนต์ และแชร์';
const _themesTh = 'ธีมลิงก์ร้าน: 3D การ์ตูน และพรีเมียม';

void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

SubscriptionStatusResult _subscription({
  bool freePlanLimited = true,
  bool statsOn = true,
}) =>
    SubscriptionStatusResult(
      userId: 'paywall-user',
      plan: 'BASIC',
      status: 'INACTIVE',
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
      postStats: statsOn
          ? const PostStatsAccess(enabled: true, included: false)
          : PostStatsAccess.off,
      freePlanPlatforms:
          freePlanLimited ? const ['TIKTOK', 'YOUTUBE_SHORTS'] : null,
    );

Future<void> _open(
  WidgetTester tester, {
  String language = 'th',
  bool freePlanLimited = true,
  bool statsOn = true,
  Key? key,
}) async {
  _tallView(tester);
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: PaywallScreen(
      key: key,
      service: _Service(),
      loadSubscription: () async => _subscription(
          freePlanLimited: freePlanLimited, statsOn: statsOn),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Whether [line] sits on the Starter card: below its name, above Pro's.
bool _onStarterCard(WidgetTester tester, String line) {
  final y = tester.getTopLeft(find.text(line)).dy;
  return y > tester.getTopLeft(find.text('Starter')).dy &&
      y < tester.getTopLeft(find.text('Pro')).dy;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'paywall-user', idToken: 'dummy-token'));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  test('paid plans add the channels the free plan cannot reach', () {
    expect(
        paidPlanExtraPlatformsList(_subscription(), (value) => value),
        'INSTAGRAM_REELS, FACEBOOK_REELS, THREADS');
    // No limit on the free plan: every plan reaches every channel, so the
    // line has nothing to sell.
    expect(
        paidPlanExtraPlatformsList(
            _subscription(freePlanLimited: false), (value) => value),
        isNull);
    expect(paidPlanExtraPlatformsList(null, (value) => value), isNull);
  });

  testWidgets('the Starter card lists channels, stats and themes once',
      (tester) async {
    await _open(tester);
    for (final line in [_channelsTh, _statsTh, _themesTh]) {
      expect(find.text(line), findsOneWidget, reason: line);
      expect(_onStarterCard(tester, line), isTrue, reason: line);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('stats show only while the server offers them', (tester) async {
    await _open(tester, statsOn: false);
    expect(find.text(_statsTh), findsNothing);
    expect(find.text(_themesTh), findsOneWidget);
  });

  testWidgets('without a free-plan channel limit no channel line shows',
      (tester) async {
    await _open(tester, freePlanLimited: false);
    expect(find.textContaining('โพสต์ได้ทุกช่องทาง'), findsNothing);
    expect(find.text(_themesTh), findsOneWidget);
  });

  testWidgets('English renders the new lines', (tester) async {
    await _open(tester, language: 'en');
    expect(
        find.text('Posts to every channel, including '
            'Instagram Reels, Facebook Reels, Threads'),
        findsOneWidget);
    expect(find.text('Post stats: views, likes, comments and shares'),
        findsOneWidget);
    expect(find.text('Store link themes: 3D, Cartoon and Premium'),
        findsOneWidget);
  });

  testWidgets('Vietnamese and Filipino render the new lines', (tester) async {
    await _open(tester, language: 'vi');
    expect(
        find.text('Đăng lên mọi kênh, gồm cả '
            'Instagram Reels, Facebook Reels, Threads'),
        findsOneWidget);
    expect(find.text('Số liệu bài đăng: lượt xem, lượt thích, bình luận và '
            'lượt chia sẻ'),
        findsOneWidget);
    expect(find.text('Giao diện Link cửa hàng: 3D, Hoạt hình và Cao cấp'),
        findsOneWidget);

    await _open(tester, language: 'tl', key: const ValueKey('tl'));
    expect(
        find.text('Makakapag-post sa lahat ng channel, kasama ang '
            'Instagram Reels, Facebook Reels, Threads'),
        findsOneWidget);
    expect(find.text('Stats ng post: views, likes, comments at shares'),
        findsOneWidget);
    expect(find.text('Mga tema ng Store link: 3D, Cartoon at Premium'),
        findsOneWidget);
  });

  test('every new English line is in the Vietnamese and Filipino catalogs',
      () {
    for (final english in const [
      'Posts to every channel, including {platforms}',
      'Post stats: views, likes, comments and shares',
      'Store link themes: 3D, Cartoon and Premium',
    ]) {
      expect(postDeeUiTranslations.containsKey(english), isTrue,
          reason: english);
    }
  });
}

class _Store implements StoreBillingGateway {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [];
  @override
  Future<StorePurchasePayload> buySubscription(String id) async =>
      throw StateError('Unexpected store purchase');
  @override
  Future<StorePurchasePayload> restoreSubscription(String id) async =>
      throw StateError('Unexpected store restore');
}

class _Service extends StoreSubscriptionService {
  _Service() : super(gateway: _Store(), useRevenueCat: false);
}
