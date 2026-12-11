import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/caption_test_navigation.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _owner = 'readiness-owner';

SubscriptionStatusResult _plan(
        {String plan = 'STARTER', bool phoneGate = false}) =>
    SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: 'ACTIVE',
      monthlyPostLimit: plan == 'BASIC' ? 3 : 120,
      usedPostsThisMonth: 0,
      remainingPostsThisMonth: phoneGate ? 0 : (plan == 'BASIC' ? 3 : 120),
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: false,
      phoneVerified: !phoneGate,
      requiresPhoneVerification: phoneGate,
    );

CaptionQuotaResult _captionQuota(String plan) => CaptionQuotaResult(
    plan: plan,
    quota: RealClipCaptionQuota(
      limit: plan == 'BASIC' ? 0 : 50,
      usedThisMonth: 0,
      remainingThisMonth: plan == 'BASIC' ? 0 : 50,
      availableGenerations: plan == 'BASIC' ? 0 : 50,
    ));

const _connected = [
  SocialConnectionResult(
      platform: 'TIKTOK', connected: true, externalAccountId: 'tiktok-seller'),
];

class _Counts {
  int quotaReads = 0;
  int phoneVerifications = 0;
  int paywallOpens = 0;
  int uploads = 0;
  int generations = 0;
}

Future<void> _openAiCardForTest(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final action = find.byKey(const ValueKey('uploader-ai-generate-button'));
  await tester.scrollUntilVisible(action, 160, scrollable: uploaderMainScroll);
  await Scrollable.ensureVisible(tester.element(action), alignment: .5);
  await tester.pumpAndSettle();
}

void main() {
  late Directory directory;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    directory = Directory.systemTemp.createTempSync('posting-readiness-');
    addTearDown(() => directory.deleteSync(recursive: true));
  });

  PickedVideoFile clip({int width = 1080, int height = 1920, String? name}) {
    final file = File('${directory.path}/clip-${width}x$height.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    return PickedVideoFile(
        name: name ?? 'clip-${width}x$height.mp4',
        path: file.path,
        sizeBytes: 512,
        width: width,
        height: height);
  }

  Future<_Counts> pump(
    WidgetTester tester, {
    PickedVideoFile? initialClip,
    PickedVideoFile? picked,
    SubscriptionStatusResult? plan,
    CaptionQuotaResult? captionQuota,
    UploaderConnectionsLoader? loadConnections,
    bool withVerifyPhone = true,
    Locale locale = const Locale('th'),
    double width = 430,
    double textScale = 1,
  }) async {
    final counts = _Counts();
    final subscription = plan ?? _plan();
    await tester.binding.setSurfaceSize(Size(width, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate
        ],
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!),
        home: Scaffold(
            body: UploaderScreen(
          draftStore: TestPublishDraftStore(ownerUserId: _owner),
          enableRevenueCatBilling: false,
          initialVideoPath: initialClip?.path,
          initialVideoName: initialClip?.name,
          initialVideoSizeBytes: initialClip?.sizeBytes,
          initialVideoWidth: initialClip?.width,
          initialVideoHeight: initialClip?.height,
          pickVideo: () async => picked,
          probePublishMedia: probeValidPublishMedia,
          loadSubscription: () async => subscription,
          loadPostQuota: () async {
            counts.quotaReads++;
            return subscription;
          },
          loadCaptionQuota: () async =>
              captionQuota ?? _captionQuota(subscription.plan),
          loadSocialConnections: loadConnections ?? () async => _connected,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          verifyPhone: withVerifyPhone
              ? (_) async => counts.phoneVerifications++
              : null,
          openPaywall: (_) async => counts.paywallOpens++,
          createUpload: (_) async {
            counts.uploads++;
            throw StateError('Readiness checks must not upload');
          },
          uploadVideoFile: (_, __) async {},
          generateRealClipCaption: (_) async {
            counts.generations++;
            throw StateError('Readiness checks must not spend AI credits');
          },
        ))));
    await tester.pumpAndSettle();
    return counts;
  }

  Future<void> show(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 120, scrollable: uploaderMainScroll);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  group('clip ratio', () {
    final fitChoice = find.byKey(const ValueKey('uploader-picture-fit-choice'));
    final whole = find.byKey(const ValueKey('uploader-picture-fit-whole'));
    final fill = find.byKey(const ValueKey('uploader-picture-fit-fill'));
    bool chosen(WidgetTester tester, Finder tile) => tester
        .widget<Semantics>(find.descendant(
            of: tile,
            matching: find.byWidgetPredicate((widget) =>
                widget is Semantics &&
                widget.properties.inMutuallyExclusiveGroup == true)))
        .properties
        .selected!;

    final fitLabel = find.byKey(const ValueKey('uploader-picture-fit-label'));
    String labelText(WidgetTester tester) =>
        tester.widget<Text>(fitLabel).data!;

    testWidgets(
        'a landscape clip offers a small switch beside its card between the '
        'whole picture and filling the screen, whole by default',
        (tester) async {
      await pump(tester, picked: clip(width: 1920, height: 1080));
      await goToUploaderStep(tester, 0);
      final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
      await show(tester, picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();

      // Inspect the preview badge before scrolling it outside ListView's
      // cache to read the choice and the duration guide below it.
      expect(find.byKey(const ValueKey('uploader-video-ratio-ok')),
          findsOneWidget);
      await show(tester, fitChoice);
      expect(find.byKey(const ValueKey('uploader-aspect-notice')),
          findsNothing);
      // Owner pick 2026-12-11: no card with two large tiles, only the switch
      // on the right of the clip card, which stays in the middle.
      expect(find.text('คลิปนี้เป็นแนวนอน'), findsNothing);
      final card = tester.getRect(
          find.byKey(const ValueKey('uploader-video-preview-open')));
      final control = tester.getRect(fitChoice);
      expect(control.left, greaterThan(card.right));
      expect(control.center.dy, closeTo(card.center.dy, 1));
      final screen = tester.getRect(find.byType(Scaffold).first);
      expect(card.center.dx, closeTo(screen.center.dx, 1));
      expect(control.right, lessThanOrEqualTo(screen.right));
      expect(labelText(tester), 'เห็นภาพครบ');
      expect(chosen(tester, whole), isTrue);
      expect(chosen(tester, fill), isFalse);

      await tester.tap(fill);
      await tester.pumpAndSettle();
      expect(chosen(tester, fill), isTrue);
      expect(chosen(tester, whole), isFalse);
      expect(labelText(tester), 'เต็มจอ');
      expect(find.textContaining('โพสต์ไม่ได้'), findsNothing);

      // A drag up slides the knob back to the whole picture.
      await tester.drag(fitChoice, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(chosen(tester, whole), isTrue);
      expect(labelText(tester), 'เห็นภาพครบ');
      await tester.drag(fitChoice, const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(chosen(tester, fill), isTrue);

      // Another clip starts from the whole picture again.
      final change = find.byKey(const ValueKey('uploader-video-preview-picker'));
      await show(tester, change);
      await tester.tap(change);
      await tester.pumpAndSettle();
      await show(tester, fitChoice);
      expect(chosen(tester, whole), isTrue);
      await goToUploaderStep(tester, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a vertical clip offers no picture choice', (tester) async {
      await pump(tester, initialClip: clip(width: 1080, height: 1350));
      await goToUploaderStep(tester, 0);
      expect(fitChoice, findsNothing);
    });

    testWidgets('the clip card hides a picker id name and shows a real one',
        (tester) async {
      await pump(tester, initialClip: clip(name: '1000001709.mp4'));
      await goToUploaderStep(tester, 0);
      expect(find.byKey(const ValueKey('uploader-video-ratio-ok')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-video-preview-name')),
          findsNothing);
      expect(find.text('1000001709.mp4'), findsNothing);
      // The badge reads "watch clip" alone: no check mark before it.
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('uploader-video-ratio-ok')),
              matching: find.byIcon(Icons.check)),
          findsNothing);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('uploader-video-ratio-ok')),
              matching: find.text('ดูคลิป')),
          findsOneWidget);
    });

    testWidgets('a real clip name stays on the card with a shadow',
        (tester) async {
      await pump(tester, initialClip: clip(name: 'โปรเสื้อยืด.mp4'));
      await goToUploaderStep(tester, 0);
      final name = find.byKey(const ValueKey('uploader-video-preview-name'));
      expect(name, findsOneWidget);
      expect(tester.widget<Text>(name).data, 'โปรเสื้อยืด.mp4');
      expect(tester.widget<Text>(name).style?.shadows, isNotEmpty);
    });

    testWidgets('a vertical 9:16 clip shows no ratio note', (tester) async {
      await pump(tester, initialClip: clip());
      await goToUploaderStep(tester, 0);
      expect(find.byKey(const ValueKey('uploader-aspect-notice')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-video-ratio-ok')),
          findsOneWidget);
    });

    testWidgets('a square clip names only the Facebook padding',
        (tester) async {
      await pump(tester, initialClip: clip(width: 1080, height: 1080));
      await goToUploaderStep(tester, 0);
      final notice = find.byKey(const ValueKey('uploader-aspect-notice'));
      await show(tester, notice);
      expect(
          find.descendant(
              of: notice,
              matching: find
                  .text('คลิปนี้ไม่ใช่ 9:16 Facebook จะเติมแถบดำให้อัตโนมัติ')),
          findsOneWidget);
    });

    for (final (code, landscape, fillTitle, other) in const [
      (
        'en',
        'This video is landscape',
        'Fill the screen',
        'This video is not 9:16. Facebook gets black bars added automatically.'
      ),
      (
        'vi',
        'Video này quay ngang',
        'Đầy màn hình',
        'Video này không phải 9:16. Bản gửi lên Facebook sẽ được tự động thêm viền đen.'
      ),
      (
        'tl',
        'Naka-landscape ang video na ito',
        'Punuin ang screen',
        'Hindi 9:16 ang video na ito. Awtomatikong lalagyan ng itim na bar para sa Facebook.'
      ),
      ('ja', 'この動画は横向きです', '画面いっぱい',
          'この動画は9:16ではありません。Facebookでは黒い帯が自動で追加されます。'),
    ]) {
      testWidgets('the picture choice is translated to $code', (tester) async {
        await pump(tester,
            initialClip: clip(width: 1280, height: 720), locale: Locale(code));
        await goToUploaderStep(tester, 0);
        await show(tester, fitChoice);
        // The switch is read out as the old card's heading and question.
        expect(tester.widget<Semantics>(fitChoice).properties.label,
            contains(landscape));
        final fillEnd = tester.widget<Semantics>(find.descendant(
            of: fill,
            matching: find.byWidgetPredicate((widget) =>
                widget is Semantics &&
                widget.properties.inMutuallyExclusiveGroup == true)));
        expect(fillEnd.properties.label, fillTitle);
        await tester.tap(fill);
        await tester.pumpAndSettle();
        expect(labelText(tester), fillTitle);
      });
      testWidgets('the not-9:16 note is translated to $code', (tester) async {
        await pump(tester,
            initialClip: clip(width: 1080, height: 1350), locale: Locale(code));
        await goToUploaderStep(tester, 0);
        final notice = find.byKey(const ValueKey('uploader-aspect-notice'));
        await show(tester, notice);
        expect(find.descendant(of: notice, matching: find.text(other)),
            findsOneWidget);
      });
    }
  });

  group('caption typing space', () {
    final progress = find.byKey(const ValueKey('uploader-step-progress'));

    void showKeyboard(WidgetTester tester) {
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
    }

    testWidgets('the step bar steps aside while the keyboard is open',
        (tester) async {
      await pump(tester, initialClip: clip());
      await goToUploaderStep(tester, 1);
      expect(progress, findsOneWidget);

      showKeyboard(tester);
      await tester.pumpAndSettle();
      // The caption keeps the room; moving on still works from the buttons.
      expect(progress, findsNothing);
      expect(find.byKey(const ValueKey('uploader-wizard-next')).hitTestable(),
          findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-wizard-back')).hitTestable(),
          findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(progress, findsOneWidget);
    });

    testWidgets('other steps keep the step bar with the keyboard open',
        (tester) async {
      await pump(tester, initialClip: clip());
      showKeyboard(tester);
      await tester.pumpAndSettle();
      expect(progress, findsOneWidget);
    });
  });

  group('posting checklist', () {
    final checklist = find.byKey(const ValueKey('uploader-posting-checklist'));
    final notConnected = find.text('ยังไม่ได้เชื่อมต่อช่องทาง');

    testWidgets(
        'with nothing connected the channels status card says so once and '
        'opens the connect page', (tester) async {
      // No clip yet and nothing connected: the first-run state.
      await pump(tester, loadConnections: () async => const []);
      expect(find.byKey(const ValueKey('uploader-step-platforms')),
          findsOneWidget);
      expect(notConnected.hitTestable(), findsOneWidget);
      // The checklist no longer repeats it, and with the phone verified it
      // has nothing to show.
      expect(checklist, findsNothing);
      expect(find.byKey(const ValueKey('uploader-checklist-connect')),
          findsNothing);
      expect(find.byKey(const ValueKey('uploader-checklist-connect-button')),
          findsNothing);

      await tester.tap(notConnected);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ConnectionsScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'the first step lists phone verification above the channels, with '
        'its action', (tester) async {
      final counts = await pump(tester,
          initialClip: clip(),
          plan: _plan(plan: 'BASIC', phoneGate: true),
          loadConnections: () async => const []);
      expect(find.byKey(const ValueKey('uploader-step-platforms')),
          findsOneWidget);
      expect(checklist.hitTestable(), findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-checklist-verify-phone')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-checklist-connect')),
          findsNothing);
      // Named once: the status card says nothing is connected.
      expect(notConnected, findsOneWidget);
      expect(tester.getBottomLeft(checklist).dy,
          lessThanOrEqualTo(tester.getTopLeft(notConnected).dy));
      expect(counts.quotaReads, 1);

      final verify =
          find.byKey(const ValueKey('uploader-checklist-verify-phone-button'));
      await show(tester, verify);
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(counts.phoneVerifications, 1);
      // The quota is read again, so a verified phone unlocks it at once.
      expect(counts.quotaReads, 2);
      expect(counts.uploads, 0);

      // The clip step no longer carries it.
      await goToUploaderStep(tester, 0);
      expect(checklist, findsNothing);
    });

    testWidgets('fits a narrow screen with large text', (tester) async {
      await pump(tester,
          initialClip: clip(),
          plan: _plan(plan: 'BASIC', phoneGate: true),
          loadConnections: () async => const [],
          width: 320,
          textScale: 2);
      final verify =
          find.byKey(const ValueKey('uploader-checklist-verify-phone-button'));
      await show(tester, verify);
      expect(verify.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stays hidden when the account can already post',
        (tester) async {
      await pump(tester, initialClip: clip());
      expect(checklist, findsNothing);
      await goToUploaderStep(tester, 0);
      expect(checklist, findsNothing);
    });

    testWidgets('a failed channel lookup is not reported as not connected',
        (tester) async {
      await pump(tester,
          initialClip: clip(),
          loadConnections: () async => throw StateError('offline'));
      expect(checklist, findsNothing);
      expect(notConnected, findsNothing);
    });

    testWidgets('without a phone flow the row points to the Account tab',
        (tester) async {
      await pump(tester,
          initialClip: clip(),
          plan: _plan(plan: 'BASIC', phoneGate: true),
          withVerifyPhone: false);
      final row = find.byKey(const ValueKey('uploader-checklist-verify-phone'));
      await show(tester, row);
      expect(
          find.byKey(const ValueKey('uploader-checklist-verify-phone-button')),
          findsNothing);
      expect(find.descendant(of: row, matching: find.textContaining('บัญชี')),
          findsOneWidget);
    });

    testWidgets('checklist copy is translated to English', (tester) async {
      await pump(tester,
          initialClip: clip(),
          plan: _plan(plan: 'BASIC', phoneGate: true),
          loadConnections: () async => const [],
          locale: const Locale('en'));
      await show(tester, checklist);
      expect(find.text('Before you can post'), findsOneWidget);
      expect(find.text('Verify your phone number'), findsOneWidget);
      expect(find.text('Connect at least 1 social account'), findsNothing);
      expect(find.text('No channels connected'), findsOneWidget);
    });

    for (final locale in const [Locale('th'), Locale('en')]) {
      testWidgets(
          'channels step omits the duplicate connect button in ${locale.languageCode}',
          (tester) async {
        await pump(tester,
            initialClip: clip(),
            loadConnections: () async => const [],
            locale: locale);
        await goToUploaderStep(tester, 2);
        final status = find.text(locale.languageCode == 'en'
            ? 'No channels connected'
            : 'ยังไม่ได้เชื่อมต่อช่องทาง');
        await show(tester, status);
        expect(status, findsOneWidget);
        expect(find.byKey(const ValueKey('uploader-connect-platforms-button')),
            findsNothing);
        expect(find.text('เชื่อมต่อช่องทาง'), findsNothing);
        expect(find.text('Connect channels'), findsNothing);
        // The "Supports TikTok, YouTube Shorts..." paragraph repeated the
        // status card (owner decision 2026-12-01).
        expect(find.textContaining('TikTok, YouTube Shorts'), findsNothing);
        final statusAction = tester.widget<GestureDetector>(find
            .ancestor(of: status, matching: find.byType(GestureDetector))
            .first);
        expect(statusAction.onTap, isNotNull);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('AI caption access', () {
    testWidgets('Basic sees an upgrade action that opens packages',
        (tester) async {
      final counts = await pump(tester,
          initialClip: clip(), plan: _plan(plan: 'BASIC'));
      await goToUploaderStep(tester, 1);
      await _openAiCardForTest(tester);
      final action = find.byKey(const ValueKey('uploader-ai-generate-button'));
      await show(tester, action);
      expect(find.descendant(of: action, matching: find.text('ดูแพ็กเกจเพื่อใช้ AI')),
          findsOneWidget);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(counts.paywallOpens, 1);
      expect(counts.uploads, 0);
      expect(counts.generations, 0);
      expect(find.textContaining('กรุณาตรวจสอบแพ็กเกจของคุณ'), findsNothing);
    });

    testWidgets('paid plans keep the generate action', (tester) async {
      await pump(tester, initialClip: clip());
      await goToUploaderStep(tester, 1);
      await _openAiCardForTest(tester);
      final action = find.byKey(const ValueKey('uploader-ai-generate-button'));
      await show(tester, action);
      expect(
          find.descendant(
              of: action, matching: find.text('สร้างแคปชั่น · 1 เครดิต')),
          findsOneWidget);
    });

    testWidgets('style summary names the style once instead of Auto x3',
        (tester) async {
      await pump(tester, initialClip: clip());
      await goToUploaderStep(tester, 1);
      await _openAiCardForTest(tester);
      final summary = find.byKey(const ValueKey('uploader-ai-style-summary'));
      await revealCaptionControl(tester, summary);
      expect(tester.widget<Text>(summary).data, 'น้ำเสียง: ให้ AI เลือก · สั้น');
      expect(find.textContaining('อัตโนมัติ · อัตโนมัติ'), findsNothing);
    });
  });
}
