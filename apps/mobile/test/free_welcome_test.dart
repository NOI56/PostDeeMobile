import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/free_welcome_copy.dart';
import 'package:postdee_mobile/features/uploader/caption_quota_strip.dart';
import 'package:postdee_mobile/features/uploader/post_quota_strip.dart';

/// The free plan's one-time welcome credits (owner decision 2026-12-07):
/// 5 post credits and 5 AI caption credits once, for 30 days after phone
/// verification, instead of a monthly allowance.
final _expires = DateTime.utc(2027, 1, 6, 5);

Map<String, Object?> _subscriptionJson({
  String plan = 'BASIC',
  Map<String, Object?>? freeWelcome,
  bool canUseAiCaptions = false,
}) =>
    {
      'userId': 'seller',
      'plan': plan,
      'status': plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      'monthlyPostLimit': 5,
      'usedPostsThisMonth': 2,
      'remainingPostsThisMonth': 3,
      'monthlyQuotaResetsAt': '2027-01-01T00:00:00.000Z',
      'canSchedule': plan != 'BASIC',
      'canUseAiCaptions': canUseAiCaptions,
      'canUseAnalytics': false,
      'phoneVerified': true,
      if (freeWelcome != null) 'freeWelcome': freeWelcome,
    };

Map<String, Object?> _welcomeJson(String status,
        {int posts = 3, int captions = 4}) =>
    {
      'postUnits': 5,
      'aiCaptions': 5,
      'days': 30,
      'status': status,
      'startedAt': status == 'ACTIVE' || status == 'EXPIRED'
          ? '2026-12-07T05:00:00.000Z'
          : null,
      'expiresAt': status == 'ACTIVE' || status == 'EXPIRED'
          ? '2027-01-06T05:00:00.000Z'
          : null,
      'remainingPostUnits': posts,
      'remainingAiCaptions': captions,
    };

FreeWelcome _welcome(FreeWelcomeStatus status,
        {int posts = 3, int captions = 4}) =>
    FreeWelcome(
      status: status,
      startedAt: status == FreeWelcomeStatus.active ||
              status == FreeWelcomeStatus.expired
          ? DateTime.utc(2026, 12, 7, 5)
          : null,
      expiresAt: status == FreeWelcomeStatus.active ||
              status == FreeWelcomeStatus.expired
          ? _expires
          : null,
      remainingPostUnits: status == FreeWelcomeStatus.active ? posts : 0,
      remainingAiCaptions: status == FreeWelcomeStatus.active ? captions : 0,
    );

SubscriptionStatusResult _basic(FreeWelcome? welcome) =>
    SubscriptionStatusResult(
      userId: 'seller',
      plan: 'BASIC',
      status: 'INACTIVE',
      monthlyPostLimit: welcome?.isActive == true ? 5 : 0,
      usedPostsThisMonth:
          welcome?.isActive == true ? 5 - welcome!.remainingPostUnits : 0,
      remainingPostsThisMonth:
          welcome?.isActive == true ? welcome!.remainingPostUnits : 0,
      availablePostUnits:
          welcome?.isActive == true ? welcome!.remainingPostUnits : 0,
      monthlyQuotaResetsAt: DateTime.utc(2027, 1, 1),
      requiresPhoneVerification:
          welcome?.status == FreeWelcomeStatus.phoneRequired,
      canSchedule: false,
      canUseAiCaptions: welcome?.isActive == true,
      canUseAnalytics: false,
      freeWelcome: welcome,
    );

Widget _host(Widget child, {Locale locale = const Locale('th')}) {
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
    home: Scaffold(
      body: Center(child: SizedBox(width: 360, child: child)),
    ),
  );
}

void main() {
  group('subscription parsing', () {
    test('reads every field of an active grant', () {
      final result = SubscriptionStatusResult.fromJson(
          _subscriptionJson(freeWelcome: _welcomeJson('ACTIVE')));
      final welcome = result.freeWelcome!;
      expect(welcome.status, FreeWelcomeStatus.active);
      expect(welcome.isActive, isTrue);
      expect(welcome.postUnits, 5);
      expect(welcome.aiCaptions, 5);
      expect(welcome.days, 30);
      expect(welcome.startedAt, DateTime.utc(2026, 12, 7, 5));
      expect(welcome.expiresAt, _expires);
      expect(welcome.remainingPostUnits, 3);
      expect(welcome.remainingAiCaptions, 4);
      expect(result.basicFreeWelcome, same(welcome));
    });

    test('an older server without the object keeps the monthly fields', () {
      final result = SubscriptionStatusResult.fromJson(_subscriptionJson());
      expect(result.freeWelcome, isNull);
      expect(result.basicFreeWelcome, isNull);
      expect(result.monthlyPostLimit, 5);
      expect(result.remainingPostsThisMonth, 3);
      expect(result.monthlyQuotaResetsAt, DateTime.utc(2027));
    });

    test('every status reads; unknown or malformed values read as missing',
        () {
      for (final (raw, status) in const [
        ('NOT_APPLICABLE', FreeWelcomeStatus.notApplicable),
        ('PHONE_REQUIRED', FreeWelcomeStatus.phoneRequired),
        ('ACTIVE', FreeWelcomeStatus.active),
        ('EXPIRED', FreeWelcomeStatus.expired),
        ('PHONE_ALREADY_USED', FreeWelcomeStatus.phoneAlreadyUsed),
      ]) {
        expect(FreeWelcome.read(_welcomeJson(raw))?.status, status);
      }
      expect(FreeWelcome.read(_welcomeJson('LATER_STATUS')), isNull);
      expect(FreeWelcome.read('ACTIVE'), isNull);
      expect(FreeWelcome.read(null), isNull);
    });

    test('bad counts never show more than the server grants', () {
      final welcome = FreeWelcome.read({
        'status': 'ACTIVE',
        'postUnits': -1,
        'aiCaptions': 'five',
        'days': 0,
        'remainingPostUnits': -3,
        'remainingAiCaptions': 2.5,
        'expiresAt': 'not a date',
      })!;
      expect(welcome.postUnits, FreeWelcome.defaultPostUnits);
      expect(welcome.aiCaptions, FreeWelcome.defaultAiCaptions);
      expect(welcome.days, FreeWelcome.defaultDays);
      expect(welcome.remainingPostUnits, 0);
      expect(welcome.remainingAiCaptions, 0);
      expect(welcome.expiresAt, isNull);
      // An ended grant has nothing left whatever the counts say.
      expect(
          FreeWelcome.read(_welcomeJson('EXPIRED', posts: 4))!
              .remainingPostUnits,
          0);
    });

    test('a paid plan never treats the object as its own', () {
      final result = SubscriptionStatusResult.fromJson(_subscriptionJson(
          plan: 'PRO', freeWelcome: _welcomeJson('NOT_APPLICABLE')));
      expect(result.freeWelcome?.status, FreeWelcomeStatus.notApplicable);
      expect(result.basicFreeWelcome, isNull);
      // A paid plan with a stray Basic status is still paid.
      final stray = SubscriptionStatusResult.fromJson(_subscriptionJson(
          plan: 'STARTER', freeWelcome: _welcomeJson('EXPIRED')));
      expect(stray.basicFreeWelcome, isNull);
    });
  });

  group('caption quota and AI caption access', () {
    Map<String, Object?> quotaJson(String plan,
            {Map<String, Object?>? welcome, int remaining = 4}) =>
        {
          'plan': plan,
          'quota': {
            'limit': plan == 'BASIC' ? (remaining > 0 ? 5 : 0) : 50,
            'usedThisMonth': plan == 'BASIC' ? 5 - remaining : 0,
            'remainingThisMonth': remaining,
            'addonRemaining': 0,
            'availableGenerations': remaining,
            if (welcome?['status'] == 'ACTIVE')
              'expiresAt': '2027-01-06T05:00:00.000Z',
          },
          if (welcome != null) 'freeWelcome': welcome,
        };

    test('Basic with an active grant opens the flow like a paid plan', () {
      final quota = CaptionQuotaResult.fromJson(
          quotaJson('BASIC', welcome: _welcomeJson('ACTIVE')));
      expect(quota.isPaid, isFalse);
      expect(quota.canUseCaptions, isTrue);
      expect(quota.usesFreeWelcome, isTrue);
      expect(quota.availableCount, 4);
      expect(quota.quota.expiresAt, _expires);
    });

    test('Basic with an expired grant stays paid-only', () {
      final quota = CaptionQuotaResult.fromJson(quotaJson('BASIC',
          welcome: _welcomeJson('EXPIRED'), remaining: 0));
      expect(quota.canUseCaptions, isFalse);
      expect(quota.usesFreeWelcome, isFalse);
      expect(quota.availableCount, 0);
    });

    test('Basic from an older server stays paid-only', () {
      final quota = CaptionQuotaResult.fromJson(quotaJson('BASIC'));
      expect(quota.freeWelcome, isNull);
      expect(quota.canUseCaptions, isFalse);
      expect(quota.availableCount, 0);
    });

    test('paid plans are unchanged and ignore a welcome object', () {
      final quota = CaptionQuotaResult.fromJson(
          quotaJson('PRO', welcome: _welcomeJson('ACTIVE'), remaining: 40));
      expect(quota.freeWelcome, isNull);
      expect(quota.canUseCaptions, isTrue);
      expect(quota.usesFreeWelcome, isFalse);
      expect(quota.availableCount, 40);
    });
  });

  group('refusals', () {
    String message(String code, FreeWelcomeStatus? status, String language) =>
        apiErrorMessage(
            ApiException('server text',
                statusCode: 402, code: code, freeWelcomeStatus: status),
            languageCode: language);

    test('a post refusal names why the welcome credits cannot pay', () {
      for (final (status, thai, english) in const [
        (
          FreeWelcomeStatus.active,
          'ใช้เครดิตฟรีครบแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ',
          'You have used all your free credits. Subscribe to a plan to keep posting.'
        ),
        (
          FreeWelcomeStatus.expired,
          'เครดิตฟรีหมดอายุแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ',
          'Your free credits have expired. Subscribe to a plan to keep posting.'
        ),
        (
          FreeWelcomeStatus.phoneAlreadyUsed,
          'เบอร์นี้เคยรับเครดิตฟรีไปแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ',
          'This phone number already received free credits. Subscribe to a plan to keep posting.'
        ),
      ]) {
        expect(message(postLimitReachedCode, status, 'th'), thai);
        expect(message(postLimitReachedCode, status, 'en'), english);
        expect(message(postLimitReachedCode, status, 'vi'),
            isNot(contains('Subscribe')));
        expect(message('PAID_PLAN_REQUIRED', status, 'th'), thai);
        expect(isFreeWelcomeRefusal(ApiException('x',
                code: postLimitReachedCode, freeWelcomeStatus: status)),
            isTrue);
      }
    });

    test('a refusal without the status keeps the earlier message', () {
      expect(message(postLimitReachedCode, null, 'th'),
          postCreditShortageMessage);
      expect(message(postLimitReachedCode, null, 'en'),
          postCreditShortageEnglishMessage);
      expect(
          isFreeWelcomeRefusal(
              const ApiException('x', code: postLimitReachedCode)),
          isFalse);
    });

    test('the pre-send check stops only an ended Basic grant', () {
      expect(freeWelcomePostBlockedMessage(_basic(null)), isNull);
      expect(
          freeWelcomePostBlockedMessage(
              _basic(_welcome(FreeWelcomeStatus.active))),
          isNull);
      expect(
          freeWelcomePostBlockedMessage(
              _basic(_welcome(FreeWelcomeStatus.active, posts: 0))),
          freeWelcomeUsedUpMessage);
      expect(
          freeWelcomePostBlockedMessage(
              _basic(_welcome(FreeWelcomeStatus.expired))),
          freeWelcomeExpiredMessage);
      expect(
          freeWelcomePostBlockedMessage(
              _basic(_welcome(FreeWelcomeStatus.phoneAlreadyUsed))),
          freeWelcomePhoneAlreadyUsedMessage);
    });
  });

  group('copy', () {
    test('uses the server numbers and never says per month', () {
      const welcome = FreeWelcome(
          postUnits: 7,
          aiCaptions: 3,
          days: 14,
          status: FreeWelcomeStatus.phoneRequired);
      expect(freeWelcomeOfferText('th', welcome),
          'ยืนยันเบอร์โทรเพื่อรับ 7 เครดิตโพสต์และ 3 เครดิตแคปชั่น AI ฟรี ใช้ได้ 14 วัน');
      expect(freeWelcomeOfferText('en', welcome),
          'Verify your phone to get 7 free post credits and 3 free AI caption credits for 14 days');
      expect(freeWelcomePlanFeatureText('en', welcome),
          'Free: 7 posts + 3 AI captions for 14 days after phone verification');
      // Without the object the default offer is named.
      expect(freeWelcomePlanFeatureText('th', null),
          'ฟรี 5 โพสต์ + 5 แคปชั่น AI ใช้ได้ 30 วันหลังยืนยันเบอร์');
      for (final language in const ['th', 'en', 'vi', 'tl', 'ja']) {
        final offer = freeWelcomeOfferText(language, welcome);
        expect(offer, contains('7'), reason: language);
        expect(offer, contains('14'), reason: language);
        expect(offer.toLowerCase(), isNot(contains('month')), reason: language);
      }
    });

    test('dates follow the interface language', () {
      expect(freeWelcomeClaimedText('th', _expires),
          'รับเครดิตฟรีแล้ว ใช้ได้ถึง 6 ม.ค. 2027');
      expect(freeWelcomeClaimedText('en', _expires),
          'Free credits received. Use them by 6 Jan 2027.');
      expect(freeWelcomePostsLeftText('th', 3, _expires),
          'เครดิตฟรีเหลือ 3 โพสต์ ใช้ได้ถึง 6 ม.ค. 2027');
      expect(freeWelcomePostsLeftText('en', 3, _expires),
          'Free post credits left: 3, until 6 Jan 2027');
      expect(freeWelcomeCaptionsUntilText('en', _expires),
          'Free caption credits last until 6 Jan 2027');
      for (final language in const ['vi', 'tl', 'ja']) {
        final text = freeWelcomePostsLeftText(language, 3, _expires);
        expect(text, isNot(startsWith('Free post')), reason: language);
        expect(text, contains('3'), reason: language);
      }
    });
  });

  group('post credit strip', () {
    testWidgets('before verifying it shows the offer, not a monthly count',
        (tester) async {
      await tester.pumpWidget(_host(PostQuotaStrip(
          subscription: _basic(_welcome(FreeWelcomeStatus.phoneRequired)))));
      expect(
          find.text('ยืนยันเบอร์โทรเพื่อรับ 5 เครดิตโพสต์และ 5 เครดิตแคปชั่น AI '
              'ฟรี ใช้ได้ 30 วัน'),
          findsOneWidget);
      expect(find.textContaining('ต่อเดือน'), findsNothing);
      expect(find.text('Basic'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('while active it shows what is left and until when',
        (tester) async {
      await tester.pumpWidget(_host(
          PostQuotaStrip(subscription: _basic(_welcome(FreeWelcomeStatus.active))),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Free post credits left: 3, until 6 Jan 2027'),
          findsOneWidget);
      expect(find.text('· 1 credit per channel'), findsOneWidget);
      expect(find.textContaining('month'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final (status, posts, text) in const [
      (
        FreeWelcomeStatus.active,
        0,
        'You have used all your free credits. Subscribe to a plan to keep posting.'
      ),
      (
        FreeWelcomeStatus.expired,
        0,
        'Your free credits have expired. Subscribe to a plan to keep posting.'
      ),
      (
        FreeWelcomeStatus.phoneAlreadyUsed,
        0,
        'This phone number already received free credits. Subscribe to a plan to keep posting.'
      ),
    ]) {
      testWidgets('${status.name} with $posts left names the way out',
          (tester) async {
        await tester.pumpWidget(_host(
            PostQuotaStrip(
                subscription: _basic(_welcome(status, posts: posts))),
            locale: const Locale('en')));
        expect(find.text(text), findsOneWidget);
        expect(
            find.byKey(
                const ValueKey('uploader-post-quota-free-welcome-ended')),
            findsOneWidget);
        expect(find.text('· 1 credit per channel'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('AI caption strip', () {
    const activeQuota = RealClipCaptionQuota(
      limit: 5,
      usedThisMonth: 1,
      remainingThisMonth: 4,
      availableGenerations: 4,
      expiresAt: null,
    );

    testWidgets('Basic active shows the welcome balance and end date',
        (tester) async {
      await tester.pumpWidget(_host(
          CaptionQuotaStrip(
              plan: 'BASIC',
              quota: activeQuota,
              freeWelcome: _welcome(FreeWelcomeStatus.active)),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('4 AI credits left'), findsOneWidget);
      expect(find.text('Free caption credits last until 6 Jan 2027'),
          findsOneWidget);
      expect(find.textContaining('Monthly'), findsNothing);
      expect(
          find.byKey(const ValueKey('uploader-ai-caption-quota-access-hint')),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Basic expired names why instead of the balance',
        (tester) async {
      await tester.pumpWidget(_host(
          CaptionQuotaStrip(
              plan: 'BASIC',
              quota: const RealClipCaptionQuota(
                  limit: 0, usedThisMonth: 0, remainingThisMonth: 0),
              freeWelcome: _welcome(FreeWelcomeStatus.expired)),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('0 AI credits left'), findsOneWidget);
      expect(
          find.text(
              'Your free credits have expired. Subscribe to a plan to keep posting.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Basic from an older server keeps the paid-plans hint',
        (tester) async {
      await tester.pumpWidget(_host(const CaptionQuotaStrip(
          plan: 'BASIC',
          quota: RealClipCaptionQuota(
              limit: 0, usedThisMonth: 0, remainingThisMonth: 0))));
      expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
