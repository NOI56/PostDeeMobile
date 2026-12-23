import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_card.dart';
import 'package:postdee_mobile/features/uploader/caption_quota_strip.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'support/caption_test_navigation.dart';

CaptionQuotaResult _quota(
    {int used = 12, int addon = 0, String plan = 'STARTER'}) {
  final limit = plan == 'BASIC' ? 0 : (plan == 'PRO' ? 120 : 50);
  final remaining = (limit - used).clamp(0, limit);
  return CaptionQuotaResult(
      plan: plan,
      quota: RealClipCaptionQuota(
        limit: limit,
        usedThisMonth: used,
        remainingThisMonth: remaining,
        addonRemaining: addon,
        availableGenerations: plan == 'BASIC' ? 0 : remaining + addon,
      ));
}

RealClipCaptionResult _generated(
        {int used = 13,
        int addon = 0,
        int limit = 50,
        bool refreshPending = false}) =>
    RealClipCaptionResult.fromJson({
      'caption': 'แคปชั่นใหม่',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': '',
      'source': {
        'videoS3Key': 'uploads/owner-a/clip.mp4',
        'mode': 'AUDIO_ONLY',
        'selectedFrameCount': 0
      },
      'quota': {
        'limit': limit,
        'usedThisMonth': used,
        'remainingThisMonth': (limit - used).clamp(0, limit),
        'addonRemaining': addon,
        'availableGenerations': (limit - used).clamp(0, limit) + addon,
        'usageRefreshPending': refreshPending,
      },
      'platformCaptions': {
        for (final platform in _platforms)
          platform: {'caption': 'แคปชั่น $platform', 'hashtags': <String>[]}
      },
    });

const _action = ValueKey('uploader-ai-generate-button');
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
];

/// The caption quota lives on the caption step; the wizard opens on
/// channels, so go there first.
Future<void> _show(WidgetTester tester, Finder target) async {
  if (find
      .byKey(const ValueKey('uploader-step-caption'), skipOffstage: false)
      .evaluate()
      .isEmpty) {
    await goToUploaderStep(tester, 1);
  }
  await revealCaptionControl(tester, target);
}

Future<void> _tick(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _advanced(WidgetTester tester) async {
  final toggle =
      find.byKey(const ValueKey('uploader-platform-captions-toggle'));
  await _show(tester, toggle);
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

Future<void> _targets(WidgetTester tester, List<String> platforms) async {
  await _show(tester, find.byKey(const ValueKey('ai-caption-target-TIKTOK')));
  for (final platform in _platforms) {
    final target = find.byKey(ValueKey('ai-caption-target-$platform'));
    if (tester.widget<FilterChip>(target).selected !=
        platforms.contains(platform)) {
      await _show(tester, target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  Future<void> pumpUploader(
    WidgetTester tester, {
    required UploaderCaptionQuotaLoader loadQuota,
    UploaderSubscriptionLoader? loadSubscription,
    UploaderRealClipCaptionGenerator? generate,
    UploaderUploadCreator? createUpload,
    Future<void> Function(BuildContext context)? openPaywall,
  }) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    final directory =
        Directory.systemTemp.createTempSync('caption-quota-main-');
    final file = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() => directory.deleteSync(recursive: true));
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: UploaderScreen(
          loadCaptionQuota: loadQuota,
          draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          initialVideoPath: file.path,
          initialVideoName: 'clip.mp4',
          initialVideoSizeBytes: 512,
          initialVideoWidth: 1080,
          initialVideoHeight: 1920,
          loadSocialConnections: () async => const [],
          enableRevenueCatBilling: false,
          loadSubscription: loadSubscription ??
              () async => const SubscriptionStatusResult(
                  userId: 'owner-a',
                  plan: 'STARTER',
                  status: 'ACTIVE',
                  canUseAiCaptions: true,
                  canSchedule: true,
                  canUseAnalytics: false),
          createUpload: createUpload ??
              (_) async => const UploadResult(
                  id: 'clip',
                  videoS3Key: 'uploads/owner-a/clip.mp4',
                  storageProvider: 'mock'),
          uploadVideoFile: (_, __) async {},
          generateRealClipCaption: generate ?? (_) async => _generated(),
          openPaywall: openPaywall ?? (_) async {},
        ))));
    await tester.pumpAndSettle();
  }

  CaptionQuotaStrip strip(WidgetTester tester) =>
      tester.widget<CaptionQuotaStrip>(find.byType(CaptionQuotaStrip));

  testWidgets('every nonempty target selection quotes one generation credit',
      (tester) async {
    await pumpUploader(tester, loadQuota: () async => _quota());
    await _advanced(tester);
    await _targets(tester, _platforms);
    final confirm = find.byKey(const ValueKey('uploader-ai-target-confirm'));
    expect(
        find.descendant(
            of: confirm, matching: find.text('สร้างแคปชั่น · 1 เครดิต')),
        findsOneWidget);
    await _targets(tester, _platforms.take(2).toList());
    expect(
        find.descendant(
            of: confirm, matching: find.text('สร้างแคปชั่น · 1 เครดิต')),
        findsOneWidget);
    await _targets(tester, []);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await closeCaptionSheet(tester);
  });

  testWidgets('four channels apply the server balance from 107 to 106',
      (tester) async {
    GenerateRealClipCaptionRequest? request;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: 13, plan: 'PRO'),
        generate: (value) async {
          request = value;
          return _generated(used: 14, limit: 120);
        });
    await _advanced(tester);
    await _targets(tester, _platforms);
    expect(strip(tester).quota.remainingThisMonth, 107);
    await generateCaption(tester);
    await tester.pumpAndSettle();
    expect(request!.toJson()['expectedCredits'], 1);
    expect(request!.platforms, _platforms);
    expect(strip(tester).quota.remainingThisMonth, 106);
    await tester.tap(find.byTooltip('กลับไปเขียนเอง'));
    await tester.pumpAndSettle();
  });

  testWidgets('one purchased credit covers four channels with monthly zero',
      (tester) async {
    GenerateRealClipCaptionRequest? request;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: 50, addon: 1),
        generate: (value) async {
          request = value;
          return _generated(used: 50);
        });
    await _advanced(tester);
    await _targets(tester, _platforms);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-ai-target-confirm')))
            .onPressed,
        isNotNull);
    await generateCaption(tester);
    await tester.pumpAndSettle();
    expect(request!.toJson()['expectedCredits'], 1);
    expect(strip(tester).quota.addonRemaining, 0);
    await tester.tap(find.byTooltip('กลับไปเขียนเอง'));
    await tester.pumpAndSettle();
  });

  testWidgets('three available credits permit all four channels for one credit',
      (tester) async {
    var uploads = 0;
    final requests = <GenerateRealClipCaptionRequest>[];
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: 49, addon: 2),
        createUpload: (_) async {
          uploads++;
          return const UploadResult(
              id: 'clip',
              videoS3Key: 'uploads/owner-a/clip.mp4',
              storageProvider: 'mock');
        },
        generate: (request) async {
          requests.add(request);
          return _generated(used: 50);
        });
    await _advanced(tester);
    await _targets(tester, _platforms);
    expect(find.textContaining('เครดิตไม่พอ'), findsNothing);
    expect(uploads, 0);
    expect(requests, isEmpty);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-ai-target-confirm')))
            .onPressed,
        isNotNull);
    await generateCaption(tester);
    await tester.pumpAndSettle();
    expect(uploads, 1);
    expect(requests.single.toJson()['expectedCredits'], 1);
    expect(requests.single.platforms, _platforms);
    await tester.tap(find.byTooltip('กลับไปเขียนเอง'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'shared caption confirms one credit and cost rejection reloads quota',
      (tester) async {
    var reads = 0;
    GenerateRealClipCaptionRequest? request;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: ++reads == 1 ? 12 : 13),
        generate: (value) async {
          request = value;
          throw const ApiException('cost confirmation required',
              statusCode: 409, code: 'AI_CAPTION_COST_CONFIRMATION_REQUIRED');
        });
    await _show(tester, find.byKey(_action));
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(request!.toJson()['expectedCredits'], 1);
    expect(request!.platforms, isEmpty);
    expect(reads, 2);
    expect(strip(tester).quota.remainingThisMonth, 37);
    expect(find.textContaining('ตรวจสอบช่องทาง'), findsOneWidget);
  });

  testWidgets('loads the real quota and shows one compact strip',
      (tester) async {
    var reads = 0;
    await pumpUploader(tester, loadQuota: () async {
      reads++;
      return _quota();
    });
    await _show(tester, find.byType(CaptionQuotaStrip));
    expect(reads, 1);
    expect(strip(tester).quota.remainingThisMonth, 38);
    expect(find.byType(CaptionQuotaStrip), findsOneWidget);
  });

  testWidgets(
      'unknown quota shows loading and failure retry instead of fake zero',
      (tester) async {
    final initial = Completer<CaptionQuotaResult>();
    var reads = 0;
    await pumpUploader(tester,
        loadQuota: () =>
            ++reads == 1 ? initial.future : Future.value(_quota()));
    await _show(
        tester, find.byKey(const ValueKey('uploader-ai-quota-loading')));
    expect(find.byType(CaptionQuotaStrip), findsNothing);
    initial.completeError(const SocketException('offline'));
    await tester.pumpAndSettle();
    await _show(tester, find.byKey(const ValueKey('uploader-ai-quota-retry')));
    expect(find.byType(CaptionQuotaStrip), findsNothing);
    await tester.tap(find.byKey(const ValueKey('uploader-ai-quota-retry')));
    await tester.pumpAndSettle();
    expect(strip(tester).quota.remainingThisMonth, 38);
  });

  testWidgets(
      'generation updates quota even when text was edited during request',
      (tester) async {
    final gate = Completer<RealClipCaptionResult>();
    await pumpUploader(tester,
        loadQuota: () async => _quota(), generate: (_) => gate.future);
    await _show(tester, find.byKey(_action));
    await tester.tap(find.byKey(_action));
    await _tick(tester);
    final field = find.byKey(const ValueKey('uploader-caption-field'));
    tester.widget<TextField>(field).controller!.text = 'ข้อความที่เขียนเอง';
    gate.complete(_generated());
    await tester.pumpAndSettle();
    expect(strip(tester).quota.remainingThisMonth, 37);
    expect(
        tester.widget<TextField>(field).controller!.text, 'ข้อความที่เขียนเอง');
  });

  testWidgets('late initial read cannot replace generation balance',
      (tester) async {
    final initial = Completer<CaptionQuotaResult>();
    await pumpUploader(tester, loadQuota: () => initial.future);
    await _show(tester, find.byKey(_action));
    await tester.tap(find.byKey(_action));
    await _tick(tester);
    initial.complete(_quota());
    await tester.pumpAndSettle();
    expect(strip(tester).quota.remainingThisMonth, 37);
  });

  testWidgets('failed generation rereads actual quota', (tester) async {
    var reads = 0;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: ++reads == 1 ? 12 : 13),
        generate: (_) async =>
            throw const ApiException('provider failed', statusCode: 502));
    await _show(tester, find.byKey(_action));
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(strip(tester).quota.remainingThisMonth, 37);
  });

  testWidgets('monthly exhaustion still allows spending purchased credits',
      (tester) async {
    var generations = 0;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: 50, addon: 8),
        generate: (_) async {
          generations++;
          return _generated(used: 50, addon: 7);
        });
    await _show(tester, find.byKey(_action));
    expect(tester.widget<PostDeeGradientButton>(find.byKey(_action)).onPressed,
        isNotNull);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(generations, 1);
    expect(strip(tester).quota.addonRemaining, 7);
  });

  testWidgets('exhausted total disables AI without blocking manual caption',
      (tester) async {
    await pumpUploader(tester, loadQuota: () async => _quota(used: 50));
    await _show(tester, find.byKey(_action));
    expect(tester.widget<PostDeeGradientButton>(find.byKey(_action)).onPressed,
        isNull);
    final field = find.byKey(const ValueKey('uploader-caption-field'));
    await _show(tester, field);
    await tester.enterText(field, 'เขียนเองได้');
    expect(tester.widget<TextField>(field).controller!.text, 'เขียนเองได้');
  });

  testWidgets('Basic shared mode shows real quota with its paid access gate',
      (tester) async {
    var uploads = 0;
    var generations = 0;
    var paywallOpens = 0;
    await pumpUploader(tester,
        openPaywall: (_) async => paywallOpens++,
        loadQuota: () async => _quota(used: 7, plan: 'BASIC', addon: 8),
        loadSubscription: () async => const SubscriptionStatusResult(
            userId: 'owner-a',
            plan: 'BASIC',
            status: 'ACTIVE',
            canUseAiCaptions: false,
            canSchedule: false,
            canUseAnalytics: false),
        createUpload: (_) async {
          uploads++;
          throw StateError('Basic must not upload an AI clip');
        },
        generate: (_) async {
          generations++;
          return _generated();
        });
    await _show(tester, find.byKey(_action));
    expect(find.byType(CaptionQuotaStrip), findsOneWidget);
    expect(strip(tester).plan, 'BASIC');
    expect(strip(tester).quota.usedThisMonth, 7);
    expect(find.text('เหลือ 0 เครดิต AI'), findsOneWidget);
    expect(
        find.text('รายเดือน 0 / 0 เครดิต', findRichText: true), findsOneWidget);
    expect(find.text('ใช้ไป 7 เครดิต'), findsOneWidget);
    expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsOneWidget);
    expect(find.text('Starter/Pro'), findsNothing);
    expect(find.textContaining('เครดิตซื้อเพิ่ม'), findsNothing);
    expect(find.textContaining('เครดิตไม่พอ'), findsNothing);
    expect(uploads, 0);
    expect(generations, 0);
    // Basic keeps the action in the toolbar and labels its upgrade purpose.
    expect(
        find.descendant(
            of: find.byKey(_action),
            matching: find.text('ดูแพ็กเกจเพื่อใช้ AI')),
        findsOneWidget);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(uploads, 0);
    expect(generations, 0);
    expect(paywallOpens, 1);
  });

  testWidgets('cached Basic quota cannot override fresh paid AI entitlement',
      (tester) async {
    var generations = 0;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: 0, plan: 'BASIC'),
        generate: (_) async {
          generations++;
          return _generated();
        });
    await _show(tester, find.byKey(_action));
    expect(strip(tester).plan, 'BASIC');
    // A stale Basic quota still checks the fresh plan before upselling.
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(generations, 1);
    expect(strip(tester).plan, 'STARTER');
    expect(strip(tester).quota.remainingThisMonth, 37);
  });

  testWidgets('Basic advanced mode retains quota and opens packages',
      (tester) async {
    var uploads = 0;
    var generations = 0;
    var paywallOpens = 0;
    await pumpUploader(tester,
        openPaywall: (_) async => paywallOpens++,
        loadQuota: () async => _quota(used: 0, plan: 'BASIC', addon: 8),
        loadSubscription: () async => const SubscriptionStatusResult(
            userId: 'owner-a',
            plan: 'BASIC',
            status: 'ACTIVE',
            canUseAiCaptions: false,
            canSchedule: false,
            canUseAnalytics: false),
        createUpload: (_) async {
          uploads++;
          throw StateError('Basic must not upload an AI clip');
        },
        generate: (_) async {
          generations++;
          return _generated();
        });
    await _advanced(tester);
    await _targets(tester, _platforms.take(2).toList());
    expect(find.byType(CaptionQuotaStrip), findsOneWidget);
    expect(strip(tester).plan, 'BASIC');
    expect(find.text('เหลือ 0 เครดิต AI'), findsOneWidget);
    expect(
        find.text('รายเดือน 0 / 0 เครดิต', findRichText: true), findsOneWidget);
    expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsOneWidget);
    expect(find.textContaining('เครดิตซื้อเพิ่ม'), findsNothing);
    expect(find.textContaining('เครดิตไม่พอ'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(_action),
            matching: find.text('ดูแพ็กเกจเพื่อใช้ AI')),
        findsOneWidget);
    expect(uploads, 0);
    expect(generations, 0);
    await generateCaption(tester);
    await tester.pumpAndSettle();
    expect(uploads, 0);
    expect(generations, 0);
    expect(paywallOpens, 1);
  });

  // The free plan's welcome credits (2026-12-07): while they run, Basic
  // uses the normal AI caption flow; once they end it stays paid-only.
  CaptionQuotaResult welcomeQuota(FreeWelcomeStatus status, int left) =>
      CaptionQuotaResult(
          plan: 'BASIC',
          freeWelcome: FreeWelcome(
              status: status,
              expiresAt: DateTime.utc(2027, 1, 6, 5),
              remainingPostUnits: status == FreeWelcomeStatus.active ? 5 : 0,
              remainingAiCaptions: left),
          quota: RealClipCaptionQuota(
            limit: status == FreeWelcomeStatus.active ? 5 : 0,
            usedThisMonth: status == FreeWelcomeStatus.active ? 5 - left : 0,
            remainingThisMonth: left,
            availableGenerations: left,
            expiresAt: status == FreeWelcomeStatus.active
                ? DateTime.utc(2027, 1, 6, 5)
                : null,
          ));
  SubscriptionStatusResult welcomeSubscription(bool active) =>
      SubscriptionStatusResult(
          userId: 'owner-a',
          plan: 'BASIC',
          status: 'INACTIVE',
          canUseAiCaptions: active,
          canSchedule: false,
          canUseAnalytics: false,
          freeWelcome: FreeWelcome(
              status: active
                  ? FreeWelcomeStatus.active
                  : FreeWelcomeStatus.expired,
              expiresAt: DateTime.utc(2027, 1, 6, 5),
              remainingPostUnits: active ? 5 : 0,
              remainingAiCaptions: active ? 4 : 0));

  testWidgets('Basic with active welcome credits writes captions',
      (tester) async {
    var generations = 0;
    var paywallOpens = 0;
    await pumpUploader(tester,
        openPaywall: (_) async => paywallOpens++,
        loadQuota: () async => welcomeQuota(FreeWelcomeStatus.active, 4),
        loadSubscription: () async => welcomeSubscription(true),
        generate: (_) async {
          generations++;
          return _generated(used: 2, limit: 5);
        });
    await _show(tester, find.byKey(_action));
    expect(find.text('เหลือ 4 เครดิต AI'), findsOneWidget);
    expect(find.text('เครดิตแคปชั่นฟรี ใช้ได้ถึง 6 ม.ค. 2027'), findsOneWidget);
    expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsNothing);
    expect(find.textContaining('รายเดือน'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(_action),
            matching: find.text('สร้างแคปชั่น · 1 เครดิต')),
        findsOneWidget);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(generations, 1);
    expect(paywallOpens, 0);
  });

  testWidgets('Basic keeps the rest of the welcome credits after a caption',
      (tester) async {
    var generations = 0;
    var paywallOpens = 0;
    await pumpUploader(tester,
        openPaywall: (_) async => paywallOpens++,
        loadQuota: () async => welcomeQuota(FreeWelcomeStatus.active, 5),
        loadSubscription: () async => welcomeSubscription(true),
        generate: (_) async =>
            _generated(used: ++generations, limit: 5));
    await _show(tester, find.byKey(_action));
    expect(find.text('เหลือ 5 เครดิต AI'), findsOneWidget);

    // Every answer leaves one credit less; the last one ends the free use.
    for (var left = 4; left >= 0; left--) {
      await tester.tap(find.byKey(_action));
      await tester.pumpAndSettle();
      expect(generations, 5 - left);
      // With a caption already there, the new one is offered in a sheet.
      final use = find.text('ใช้แคปชั่นนี้');
      if (use.evaluate().isNotEmpty) {
        await tester.tap(use);
        await tester.pumpAndSettle();
      }
      await _show(tester, find.byKey(_action));
      expect(strip(tester).freeWelcome?.isActive, isTrue);
      expect(find.text('เหลือ $left เครดิต AI'), findsOneWidget);
      expect(find.text('AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป'), findsNothing);
      expect(
          find.descendant(
              of: find.byKey(_action),
              matching: find.text(left > 0
                  ? 'สร้างแคปชั่น · 1 เครดิต'
                  : 'ดูแพ็กเกจเพื่อใช้ AI')),
          findsOneWidget);
    }
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(generations, 5);
    expect(paywallOpens, 1);
  });

  testWidgets('Basic with used-up welcome caption credits opens the plans',
      (tester) async {
    var generations = 0;
    var paywallOpens = 0;
    await pumpUploader(tester,
        openPaywall: (_) async => paywallOpens++,
        loadQuota: () async => welcomeQuota(FreeWelcomeStatus.active, 0),
        loadSubscription: () async => welcomeSubscription(true),
        generate: (_) async {
          generations++;
          return _generated();
        });
    await _show(tester, find.byKey(_action));
    expect(
        find.descendant(
            of: find.byKey(_action),
            matching: find.text('ดูแพ็กเกจเพื่อใช้ AI')),
        findsOneWidget);
    expect(find.textContaining('เครดิตไม่พอ'), findsNothing);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(generations, 0);
    expect(paywallOpens, 1);
  });

  testWidgets('Basic with expired welcome credits stays paid-only',
      (tester) async {
    var generations = 0;
    var paywallOpens = 0;
    await pumpUploader(tester,
        openPaywall: (_) async => paywallOpens++,
        loadQuota: () async => welcomeQuota(FreeWelcomeStatus.expired, 0),
        loadSubscription: () async => welcomeSubscription(false),
        generate: (_) async {
          generations++;
          return _generated();
        });
    await _show(tester, find.byKey(_action));
    expect(find.text('เครดิตฟรีหมดอายุแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ'),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(_action),
            matching: find.text('ดูแพ็กเกจเพื่อใช้ AI')),
        findsOneWidget);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(generations, 0);
    expect(paywallOpens, 1);
  });

  testWidgets('account replacement discards old balance and late generation',
      (tester) async {
    final gate = Completer<RealClipCaptionResult>();
    var reads = 0;
    await pumpUploader(tester,
        loadQuota: () async => _quota(used: ++reads == 1 ? 12 : 2),
        generate: (_) => gate.future);
    await _show(tester, find.byKey(_action));
    await generateCaption(tester);
    await _tick(tester);
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await tester.pumpAndSettle();
    gate.complete(_generated());
    await tester.pumpAndSettle();
    expect(strip(tester).quota.remainingThisMonth, 48);
  });

  testWidgets('canceling platform preview keeps the updated usage',
      (tester) async {
    await pumpUploader(tester, loadQuota: () async => _quota());
    final toggle =
        find.byKey(const ValueKey('uploader-platform-captions-toggle'));
    await _show(tester, toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final target = find.byKey(const ValueKey('ai-caption-target-TIKTOK'));
    await _show(tester, target);
    if (!tester.widget<FilterChip>(target).selected) {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await generateCaption(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-platform-ai-preview')),
        findsOneWidget);
    expect(strip(tester).quota.remainingThisMonth, 37);
    await tester.tap(find.byTooltip('กลับไปเขียนเอง'));
    await tester.pumpAndSettle();
    expect(strip(tester).quota.remainingThisMonth, 37);
  });

  testWidgets('refund with pending usage refresh rereads authoritative balance',
      (tester) async {
    var reads = 0;
    await pumpUploader(tester,
        loadQuota: () async {
          reads++;
          return _quota();
        },
        generate: (_) async => _generated(refreshPending: true));
    await _show(tester, find.byKey(_action));
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(strip(tester).quota.remainingThisMonth, 38);
  });

  testWidgets(
      'same account signed in again cannot receive an earlier session read',
      (tester) async {
    var reads = 0;
    final firstRead = Completer<CaptionQuotaResult>();
    await pumpUploader(tester,
        loadQuota: () =>
            ++reads == 1 ? firstRead.future : Future.value(_quota(used: 2)));
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'owner-a', idToken: 'another-sign-in'));
    await tester.pumpAndSettle();
    firstRead.complete(_quota());
    await tester.pumpAndSettle();
    await _show(tester, find.byType(CaptionQuotaStrip));
    expect(strip(tester).quota.remainingThisMonth, 48);
  });

  testWidgets('app resume refreshes the quota', (tester) async {
    var reads = 0;
    await pumpUploader(tester, loadQuota: () async => _quota(used: ++reads));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(reads, 2);
  });
}
