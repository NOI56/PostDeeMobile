import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_extractor.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_visual_proxy_extractor.dart';
import 'package:postdee_mobile/features/captions/caption_tier_store.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'support/caption_test_navigation.dart';
import 'support/line_break_expectations.dart';

const _action = ValueKey('uploader-ai-generate-button');
const _smartChip = ValueKey('uploader-ai-caption-tier-smart');
const _standardChip = ValueKey('uploader-ai-caption-tier-standard');
const _planNote = ValueKey('uploader-ai-caption-tier-plan-note');

class _MemoryTierStore implements CaptionTierStore {
  _MemoryTierStore([Map<String, String>? initial]) : values = {...?initial};
  final Map<String, String> values;
  Future<String>? loadGate;
  @override
  Future<String> load(String ownerUserId) async =>
      loadGate == null ? values[ownerUserId] ?? captionTierStandard : await loadGate!;
  @override
  Future<void> save(String ownerUserId, String tier) async =>
      values[ownerUserId] = tier;
}

RealClipCaptionResult _result(
        {String? tier, String? answeredBy, int charged = 1}) =>
    RealClipCaptionResult.fromJson({
      'caption': 'แคปชั่นจาก AI',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': 'แคปชั่นจาก AI',
      if (tier != null) 'captionTier': tier,
      if (answeredBy != null) 'answeredBy': answeredBy,
      'source': {
        'videoS3Key': 'uploads/owner-a/clip.mp4',
        'mode': 'AUDIO_WITH_FRAMES',
        'selectedFrameCount': 1
      },
      'quota': {
        'limit': 50,
        'usedThisMonth': 12 + charged,
        'remainingThisMonth': 38 - charged,
        'addonRemaining': 0,
        'availableGenerations': 38 - charged,
        'requestedCredits': 2,
        'chargedCredits': charged
      },
    });

File _tempFile(String name, int size) {
  final directory = Directory.systemTemp.createTempSync('caption-tier-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  return File('${directory.path}/$name')
    ..writeAsBytesSync(List.filled(size, 3));
}

class _Fixture {
  _Fixture({
    this.plan = 'STARTER',
    this.smartEnabled = true,
    this.videoSizeBytes = 512,
    Map<String, String>? storedTiers,
    this.result,
    this.generatorGate,
    this.previewFails = false,
    this.previewGate,
  }) : tierStore = _MemoryTierStore(storedTiers);

  final String plan;
  final bool smartEnabled;
  final int videoSizeBytes;
  final _MemoryTierStore tierStore;
  final RealClipCaptionResult? result;
  final Completer<RealClipCaptionResult>? generatorGate;
  Future<CaptionQuotaResult>? quotaGate;
  /// Holds the clip upload open until completed; null uploads at once.
  Completer<void>? uploadGate;
  final bool previewFails;
  /// When set, the Smart preview runs through the cancellable extractor and
  /// finishes only when this completes, or stops when it is cancelled.
  final Completer<void>? previewGate;
  /// When set, a cancelled preview keeps running until this completes, as a
  /// native encode takes a moment to stop.
  Completer<void>? previewStopGate;
  int previewStarts = 0;
  int previewCancels = 0;
  int activePreviews = 0;
  int maxActivePreviews = 0;
  final uploads = <CreateUploadRequest>[];
  final requests = <GenerateRealClipCaptionRequest>[];
  /// When the latest generate request was sent, on the test's fake clock.
  DateTime? requestSentAt;
  int quotaLoads = 0;
  int previewExtractions = 0;
  int audioExtractions = 0;

  Widget app({Locale locale = const Locale('th')}) {
    final video = _tempFile('clip.mp4', 512);
    return MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: UploaderScreen(
          loadCaptionQuota: () async {
            quotaLoads++;
            if (quotaGate != null) return await quotaGate!;
            final paid = plan != 'BASIC';
            return CaptionQuotaResult(
              plan: plan,
              smartTierEnabled: smartEnabled,
              quota: paid
                  ? const RealClipCaptionQuota(
                      limit: 50,
                      usedThisMonth: 12,
                      remainingThisMonth: 38,
                      addonRemaining: 0,
                      availableGenerations: 38)
                  : const RealClipCaptionQuota(
                      limit: 0,
                      usedThisMonth: 0,
                      remainingThisMonth: 0,
                      addonRemaining: 0,
                      availableGenerations: 0),
            );
          },
          captionTierStore: tierStore,
          draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          initialVideoPath: video.path,
          initialVideoName: 'clip.mp4',
          initialVideoSizeBytes: videoSizeBytes,
          initialVideoWidth: 1080,
          initialVideoHeight: 1920,
          loadSocialConnections: () async => const [],
          enableRevenueCatBilling: false,
          loadSubscription: () async => SubscriptionStatusResult(
              userId: 'owner-a',
              plan: plan,
              status: 'ACTIVE',
              canUseAiCaptions: plan != 'BASIC',
              canSchedule: plan != 'BASIC',
              canUseAnalytics: false),
          extractFrames: (_, {int maxFrames = aiCaptionMaxFrames}) async =>
              [_tempFile('frame_1.jpg', 64)],
          extractCaptionAudio: (_) async {
            audioExtractions++;
            final file = _tempFile('postdee-ai-edit-audio.m4a', 256);
            return CaptionAudioArtifact(
                file: file, workingDirectory: file.parent);
          },
          extractCaptionVisualProxy: (_) async {
            previewExtractions++;
            if (previewFails) {
              throw const CaptionVisualProxyException(
                  CaptionVisualProxyFailure.ffmpegFailed);
            }
            final file = _tempFile('caption-preview.mp4', 2048);
            return CaptionVisualProxyArtifact(
                file: file, workingDirectory: file.parent);
          },
          extractCancellableCaptionVisualProxy: previewGate == null
              ? null
              : (_, cancellation) async {
                  previewStarts++;
                  activePreviews++;
                  if (activePreviews > maxActivePreviews) {
                    maxActivePreviews = activePreviews;
                  }
                  try {
                    await Future.any(
                        [previewGate!.future, cancellation.whenCancelled]);
                    if (cancellation.isCancelled) {
                      previewCancels++;
                      await previewStopGate?.future;
                      throw const CaptionVisualProxyException(
                          CaptionVisualProxyFailure.cancelled);
                    }
                    final file = _tempFile('caption-preview.mp4', 2048);
                    return CaptionVisualProxyArtifact(
                        file: file, workingDirectory: file.parent);
                  } finally {
                    activePreviews--;
                  }
                },
          createUpload: (request) async {
            uploads.add(request);
            return UploadResult(
              id: 'upload-${uploads.length}',
              videoS3Key:
                  'uploads/owner-a/${uploads.length}/${request.fileName}',
              storageProvider: 'mock',
            );
          },
          uploadVideoFile: (_, __) async {
            final gate = uploadGate;
            if (gate != null) await gate.future;
          },
          generateRealClipCaption: (request) async {
            requests.add(request);
            requestSentAt = clock.now();
            return generatorGate?.future ?? result ?? _result();
          },
        ),
      ),
    );
  }
}

Future<void> _openAiCard(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 1);
}

Future<void> _reveal(WidgetTester tester, Key key) async {
  await revealCaptionControl(tester, find.byKey(key));
}

Future<void> _tapGenerate(WidgetTester tester, {bool settle = true}) async {
  await generateCaption(tester, settle: false);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

String _buttonLabel(WidgetTester tester) => tester
    .widgetList<Text>(
        find.descendant(of: find.byKey(_action), matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

void main() {
  late List<bool> screenAwakeCalls;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final previousSetter = PostDeeScreenAwake.setter;
    screenAwakeCalls = <bool>[];
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (keepOn) async => screenAwakeCalls.add(keepOn);
    addTearDown(() {
      PostDeeScreenAwake.setter = previousSetter;
      PostDeeScreenAwake.resetHoldsForTest();
    });
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'an older server without Smart shows no picker and sends Standard',
      (tester) async {
    final fixture = _Fixture(smartEnabled: false);
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    expect(find.byKey(_smartChip), findsNothing);
    await _tapGenerate(tester);
    expect(fixture.requests.single.captionTier, captionTierStandard);
    expect(
        fixture.requests.single.toJson().containsKey('captionTier'), isFalse);
    expect(fixture.requests.single.expectedCredits, 1);
  });

  testWidgets('a late Smart preference cannot charge more than the modal quote',
      (tester) async {
    final loaded = Completer<String>();
    final fixture = _Fixture()..tierStore.loadGate = loaded.future;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await tester.pumpWidget(fixture.app(locale: const Locale('en')));
    await _openAiCard(tester);
    final separate = find.byKey(const ValueKey('uploader-platform-captions-toggle'));
    await _reveal(tester, const ValueKey('uploader-platform-captions-toggle'));
    await tester.tap(separate);
    await tester.pumpAndSettle();
    await _reveal(tester, _action);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('uploader-ai-target-confirm'));
    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS']) {
      await tester.tap(find.byKey(ValueKey('ai-caption-target-$platform')));
      await tester.pumpAndSettle();
    }
    expect(find.descendant(of: confirm,
        matching: find.text('Generate captions · 1 credit')), findsOneWidget);

    loaded.complete(captionTierSmart);
    await tester.pumpAndSettle();
    expect(find.descendant(of: confirm,
        matching: find.text('Generate captions · 1 credit')), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(fixture.uploads, isEmpty,
        reason: 'A changed tier must be requoted before any paid preparation');
    expect(fixture.requests, isEmpty,
        reason: 'The accepted one-credit quote must never become a two-credit request');
    expect(find.byKey(const ValueKey('uploader-ai-caption-info')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-target-sheet')), findsNothing);

    await _reveal(tester, _action);
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
    expect(find.descendant(of: confirm,
        matching: find.text('Generate captions · 2 credits')), findsOneWidget);
    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS']) {
      final chip = find.byKey(ValueKey('ai-caption-target-$platform'));
      if (!tester.widget<FilterChip>(chip).selected) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(fixture.requests, hasLength(1));
    expect(fixture.requests.single.captionTier, captionTierSmart);
    expect(fixture.requests.single.expectedCredits, 2);
    expect(fixture.requests.single.platforms, ['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('open settings refresh when the stored tier finishes loading',
      (tester) async {
    final loaded = Completer<String>();
    final fixture = _Fixture()..tierStore.loadGate = loaded.future;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await tester.pumpWidget(fixture.app(locale: const Locale('en')));
    await _openAiCard(tester);
    await openCaptionSettings(tester);
    expect(tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.byKey(_smartChip)).selected, isFalse);

    loaded.complete(captionTierSmart);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-ai-settings-sheet')), findsOneWidget);
    expect(tester.widget<ChoiceChip>(find.byKey(_smartChip)).selected, isTrue,
        reason: 'The open sheet must reflect the newly loaded preference');
    expect(tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isFalse);
    expect(fixture.uploads, isEmpty);
    expect(fixture.requests, isEmpty);
    await closeCaptionSheet(tester);
    expect(_buttonLabel(tester), contains('2 credits'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('open settings refresh Smart availability after the quota loads',
      (tester) async {
    final loaded = Completer<CaptionQuotaResult>();
    final fixture = _Fixture()..quotaGate = loaded.future;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await tester.pumpWidget(fixture.app(locale: const Locale('en')));
    await _openAiCard(tester);
    await openCaptionSettings(tester);
    expect(find.byKey(_smartChip), findsNothing);

    loaded.complete(const CaptionQuotaResult(
        plan: 'PRO',
        smartTierEnabled: true,
        quota: RealClipCaptionQuota(
            limit: 120, usedThisMonth: 0, remainingThisMonth: 120)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-ai-settings-sheet')), findsOneWidget);
    expect(find.byKey(_smartChip), findsOneWidget,
        reason: 'The user need not reopen settings after quota verification');
    expect(tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isTrue);
    await tester.tap(find.byKey(_smartChip));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(_smartChip)).selected, isTrue);
    expect(fixture.uploads, isEmpty);
    expect(fixture.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'choosing Smart doubles the shown price, sends the tier and is remembered',
      (tester) async {
    final fixture = _Fixture(
        result:
            _result(tier: captionTierSmart, answeredBy: 'primary', charged: 2));
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    await tester.tap(find.byKey(_smartChip));
    await tester.pumpAndSettle();
    expect(fixture.tierStore.values['owner-a'], captionTierSmart);
    expect(_buttonLabel(tester), contains('2 เครดิต'));
    expect(
        find.text(
            'ภาษาลื่นขึ้น พลาดน้อยลง AI ดูทั้งคลิป ใช้เวลานานขึ้น (ส่วนใหญ่ไม่เกิน 1 นาที)'),
        findsOneWidget);
    await _tapGenerate(tester);
    final request = fixture.requests.single;
    expect(request.captionTier, captionTierSmart);
    expect(request.toJson()['captionTier'], 'smart');
    expect(request.expectedCredits, 2);
    expect(request.selectedFrameKeys, hasLength(1));
  });

  testWidgets('the remembered Smart choice loads for the same account',
      (tester) async {
    final fixture = _Fixture(storedTiers: {'owner-a': captionTierSmart});
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    expect(tester.widget<ChoiceChip>(find.byKey(_smartChip)).selected, isTrue);
    expect(
        tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isFalse);
    expect(find.byKey(_planNote), findsNothing,
        reason: 'A paid plan can use the choice now, so no plan note');
  });

  testWidgets(
      'a plan without AI captions still sees the mode choice and can pick ahead',
      (tester) async {
    final fixture = _Fixture(plan: 'BASIC');
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    expect(find.byKey(_standardChip), findsOneWidget);
    expect(find.byKey(_smartChip), findsOneWidget);
    expect(find.text('มาตรฐาน · 1 เครดิต/ครั้ง'), findsOneWidget);
    expect(find.text('ฉลาดพิเศษ · 2 เครดิต/ครั้ง'), findsOneWidget);
    expect(find.byKey(_planNote), findsOneWidget);
    expect(findDisplayText('เลือกไว้ก่อนได้ ใช้ได้เมื่อสมัครแพ็กเกจ'),
        findsOneWidget);

    await tester.tap(find.byKey(_smartChip));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(_smartChip)).selected, isTrue);
    expect(fixture.tierStore.values['owner-a'], captionTierSmart,
        reason: 'The choice is kept for when the seller subscribes');
    await closeCaptionSheet(tester);
    expect(_buttonLabel(tester), contains('ดูแพ็กเกจ'),
        reason: 'The AI button stays the see-packages button on this plan');
    expect(fixture.uploads, isEmpty);
    expect(fixture.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plan without AI captions keeps the picker hidden without Smart',
      (tester) async {
    final fixture = _Fixture(plan: 'BASIC', smartEnabled: false);
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await openCaptionSettings(tester);
    expect(find.byKey(_smartChip), findsNothing);
    expect(find.byKey(_planNote), findsNothing);
  });

  for (final (locale, note) in const [
    ('en', 'You can choose now. It applies once you subscribe to a plan.'),
    ('vi', 'Bạn có thể chọn trước. Lựa chọn sẽ được dùng khi bạn đăng ký gói.'),
    (
      'tl',
      'Puwede kang pumili ngayon. Gagamitin ito kapag nag-subscribe ka sa isang plan.'
    ),
  ]) {
    testWidgets('the plan note reads in $locale', (tester) async {
      final fixture = _Fixture(plan: 'BASIC');
      await tester.pumpWidget(fixture.app(locale: Locale(locale)));
      await _openAiCard(tester);
      await _reveal(tester, _smartChip);
      expect(findDisplayText(note), findsOneWidget);
    });
  }

  testWidgets(
      'Smart on a large clip sends the 480p preview video with frames, Standard sends audio',
      (tester) async {
    final smart = _Fixture(
        videoSizeBytes: 20000000, storedTiers: {'owner-a': captionTierSmart});
    await tester.pumpWidget(smart.app());
    await _openAiCard(tester);
    await _tapGenerate(tester);
    expect(smart.previewExtractions, 1);
    expect(smart.audioExtractions, 0);
    expect(smart.requests.single.videoS3Key, isNotNull);
    expect(smart.requests.single.audioS3Key, isNull);
    expect(smart.uploads.first.fileName, 'caption-preview.mp4');
    expect(smart.requests.single.selectedFrameKeys, hasLength(1));

    final standard = _Fixture(videoSizeBytes: 20000000);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(standard.app());
    await _openAiCard(tester);
    await _tapGenerate(tester);
    expect(standard.audioExtractions, 1);
    expect(standard.previewExtractions, 0);
    expect(standard.requests.single.audioS3Key, isNotNull);
  });

  testWidgets(
      'a failed Smart preview sends nothing and offers Standard instead',
      (tester) async {
    final fixture = _Fixture(
        videoSizeBytes: 20000000,
        previewFails: true,
        storedTiers: {'owner-a': captionTierSmart});
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _tapGenerate(tester);
    expect(fixture.requests, isEmpty);
    expect(fixture.uploads, isEmpty);
    expect(find.text(aiCaptionSmartPreviewFailedMessage), findsOneWidget);
    final useStandard = find.text('ใช้โหมดมาตรฐานแทน');
    await tester.ensureVisible(useStandard);
    await tester.tap(useStandard);
    await tester.pumpAndSettle();
    await _reveal(tester, _standardChip);
    expect(
        tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isTrue);
    expect(fixture.tierStore.values['owner-a'], captionTierStandard);
    expect(find.text(aiCaptionSmartPreviewFailedMessage), findsNothing);
  });

  testWidgets(
      'Smart answered by the backup says which AI wrote it and keeps the Smart price',
      (tester) async {
    final fixture = _Fixture(
        storedTiers: {'owner-a': captionTierSmart},
        result:
            _result(tier: captionTierSmart, answeredBy: 'backup', charged: 2));
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _tapGenerate(tester);
    final navigator =
        tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    await _openAiCard(tester);
    expect(find.text(aiCaptionSmartBackupMessage), findsOneWidget);
  });

  test('a slow network still gets a minute for Standard and 90 s for Smart', () {
    // Owner, 2026-11-28: sellers can wait longer; 30 s / 60 s from the tap
    // left little room for uploading on a slow mobile network.
    expect(aiCaptionStandardTimeLimit, const Duration(seconds: 60));
    expect(aiCaptionSmartTimeLimit, const Duration(seconds: 90));
    expect(aiCaptionTimeLimit(captionTierStandard), aiCaptionStandardTimeLimit);
    expect(aiCaptionTimeLimit(captionTierSmart), aiCaptionSmartTimeLimit);
  });

  for (final (tier, limit) in [
    (captionTierStandard, aiCaptionStandardTimeLimit),
    (captionTierSmart, aiCaptionSmartTimeLimit),
  ]) {
    testWidgets(
        '$tier ends at its ${limit.inSeconds}-second limit with no credits used',
        (tester) async {
      final gate = Completer<RealClipCaptionResult>();
      final fixture =
          _Fixture(generatorGate: gate, storedTiers: {'owner-a': tier});
      await tester.pumpWidget(fixture.app());
      await _openAiCard(tester);
      await _reveal(tester, _action);
      final tappedAt = tester.binding.clock.now();
      await tester.tap(find.byKey(_action));
      await tester.pump(const Duration(milliseconds: 100));
      expect(fixture.requests, hasLength(1));
      final loadsBefore = fixture.quotaLoads;

      // Up to the mode's usual time the button names the writing stage.
      final usual = aiCaptionUsualTime(tier);
      final beforeUsual =
          tappedAt.add(usual).subtract(const Duration(milliseconds: 1));
      final untilBeforeUsual = beforeUsual.difference(tester.binding.clock.now());
      expect(untilBeforeUsual, greaterThan(Duration.zero));
      await tester.pump(untilBeforeUsual);
      expect(_buttonLabel(tester), 'AI กำลังเขียนแคปชั่น');
      // Past it the request keeps waiting and says the AI is in demand.
      await tester.pump(const Duration(milliseconds: 2));
      expect(_buttonLabel(tester), aiCaptionQueueWaitMessage);
      expect(find.text(aiCaptionBusyMessage), findsNothing);
      expect(fixture.quotaLoads, loadsBefore);

      // The AI's limit starts when the request is sent, not at the tap.
      // requestSentAt is on the zone clock, which has another start time.
      final beforeDeadline = fixture.requestSentAt!.add(limit)
          .subtract(const Duration(milliseconds: 1));
      final untilBeforeDeadline = beforeDeadline.difference(clock.now());
      expect(untilBeforeDeadline, greaterThan(Duration.zero));
      await tester.pump(untilBeforeDeadline);
      expect(find.text(aiCaptionBusyMessage), findsNothing);
      expect(_buttonLabel(tester), aiCaptionQueueWaitMessage);
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(aiCaptionBusyMessage), findsOneWidget);
      expect(find.text(aiCaptionQueueWaitMessage), findsNothing);
      expect(fixture.quotaLoads, greaterThan(loadsBefore));
      // The request was told how long it may still wait: no more than the
      // mode's limit, and no separate queue time.
      final request = fixture.requests.single;
      expect(request.clientTimeout, isNotNull);
      expect(request.clientTimeout! <= limit, isTrue);
      expect(request.toJson().containsKey('queueAllowanceMs'), isFalse);
    });
  }

  test('Standard usually answers within 30 s and Smart within a minute', () {
    expect(aiCaptionUsualTime(captionTierStandard), const Duration(seconds: 30));
    expect(aiCaptionUsualTime(captionTierSmart), const Duration(seconds: 60));
    expect(aiCaptionUsualTime(captionTierStandard) < aiCaptionStandardTimeLimit,
        isTrue);
    expect(aiCaptionUsualTime(captionTierSmart) < aiCaptionSmartTimeLimit,
        isTrue);
  });

  testWidgets(
      'an upload that outlasts the usual time sends the request without the '
      'busy-AI note', (tester) async {
    final fixture = _Fixture(generatorGate: Completer<RealClipCaptionResult>())
      ..uploadGate = Completer<void>();
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _action);
    final tappedAt = tester.binding.clock.now();
    await tester.tap(find.byKey(_action));
    await tester.pump(const Duration(milliseconds: 100));
    expect(fixture.requests, isEmpty);
    final afterUsual = tappedAt
        .add(aiCaptionUsualTime(captionTierStandard))
        .add(const Duration(seconds: 1));
    await tester.pump(afterUsual.difference(tester.binding.clock.now()));
    fixture.uploadGate!.complete();
    for (var i = 0; i < 10 && fixture.requests.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.requests, hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    expect(_buttonLabel(tester), 'AI กำลังเขียนแคปชั่น');
    expect(find.text(aiCaptionQueueWaitMessage), findsNothing);
    await tester.pump(aiCaptionStandardTimeLimit);
    await tester.pumpAndSettle();
    expect(find.text(aiCaptionBusyMessage), findsOneWidget);
  });

  testWidgets(
      'English shows the mode picker, the busy-AI note and the time-limit '
      'message', (tester) async {
    final fixture = _Fixture(generatorGate: Completer<RealClipCaptionResult>());
    await tester.pumpWidget(fixture.app(locale: const Locale('en')));
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    expect(find.text('Standard · 1 credit per use'), findsOneWidget);
    expect(find.text('Smart · 2 credits per use'), findsOneWidget);
    expect(
        find.text(
            'AI listens to your clip and looks at its frames, usually with a result within 30 seconds.'),
        findsOneWidget);
    await _tapGenerate(tester, settle: false);
    await tester.pump(aiCaptionUsualTime(captionTierStandard) +
        const Duration(seconds: 1));
    expect(_buttonLabel(tester),
        'Many people are using AI right now, so this may take a little longer.');
    await tester.pump(aiCaptionStandardTimeLimit);
    await tester.pumpAndSettle();
    expect(
        find.text(
            'AI is busy right now. No credits were used this time. Your text is unchanged. Please try again.'),
        findsOneWidget);
  });

  group('every AI slot busy (503 AI_MEDIA_BUSY)', () {
    const busy = ApiException(
        'AI caption is busy right now. Please try again in a moment.',
        statusCode: 503,
        code: 'AI_MEDIA_BUSY');

    testWidgets('says the AI is busy, not that PostDee is down',
        (tester) async {
      final gate = Completer<RealClipCaptionResult>();
      final fixture = _Fixture(generatorGate: gate);
      await tester.pumpWidget(fixture.app());
      await _openAiCard(tester);
      await _tapGenerate(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(fixture.requests, hasLength(1));
      gate.completeError(busy);
      await tester.pumpAndSettle();

      expect(find.text(aiCaptionBusyMessage), findsOneWidget);
      expect(find.text('ระบบ PostDee ไม่พร้อมใช้งานชั่วคราว กรุณาลองใหม่ภายหลัง'),
          findsNothing);
      expect(PostDeeScreenAwake.activeHolds, 0);
      // The seller can try again at once.
      expect(_buttonLabel(tester), isNot('AI กำลังเขียนแคปชั่น'));
    });

    testWidgets('English says the AI is busy and no credits were used',
        (tester) async {
      final gate = Completer<RealClipCaptionResult>();
      final fixture = _Fixture(generatorGate: gate);
      await tester.pumpWidget(fixture.app(locale: const Locale('en')));
      await _openAiCard(tester);
      await _tapGenerate(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(fixture.requests, hasLength(1));
      gate.completeError(busy);
      await tester.pumpAndSettle();

      expect(
          find.text(
              'AI is busy right now. No credits were used this time. Your text is unchanged. Please try again.'),
          findsOneWidget);
      expect(
          find.text(
              'PostDee is temporarily unavailable. Please try again later.'),
          findsNothing);
    });
  });

  group('the phone preparing the Smart preview', () {
    _Fixture slowPreview() => _Fixture(
        videoSizeBytes: 20000000,
        storedTiers: {'owner-a': captionTierSmart},
        previewGate: Completer<void>());

    testWidgets(
        'a limit reached on the phone blames the phone, charges nothing and '
        'the retry reuses the running preview', (tester) async {
      final fixture = slowPreview();
      await tester.pumpWidget(fixture.app());
      await _openAiCard(tester);
      expect(fixture.previewStarts, 1,
          reason: 'Opening the caption step starts the preview');

      await _reveal(tester, _action);
      await tester.tap(find.byKey(_action));
      await tester.pump(const Duration(milliseconds: 100));
      expect(PostDeeScreenAwake.activeHolds, 1,
          reason: 'The screen stays on while the caption is on its way');
      expect(screenAwakeCalls, [true]);

      await tester.pump(aiCaptionSmartTimeLimit);
      await tester.pumpAndSettle();

      expect(find.text(aiCaptionPhoneSlowSmartMessage), findsOneWidget);
      expect(find.text(aiCaptionBusyMessage), findsNothing);
      // Nothing left the phone, so nothing could be charged.
      expect(fixture.uploads, isEmpty);
      expect(fixture.requests, isEmpty);
      expect(find.text('ใช้โหมดมาตรฐานแทน'), findsOneWidget);
      expect(PostDeeScreenAwake.activeHolds, 0);
      expect(screenAwakeCalls, [true, false]);
      // The quota reload after the failure starts no second encode, and the
      // first one keeps going for the retry.
      expect(fixture.previewStarts, 1);
      expect(fixture.previewCancels, 0);

      fixture.previewGate!.complete();
      await tester.pumpAndSettle();
      await _tapGenerate(tester);

      expect(fixture.previewStarts, 1);
      expect(fixture.requests.single.captionTier, captionTierSmart);
      expect(fixture.uploads.first.fileName, 'caption-preview.mp4');
      expect(find.text(aiCaptionPhoneSlowSmartMessage), findsNothing);
      expect(PostDeeScreenAwake.activeHolds, 0);
    });

    testWidgets(
        'a slow preview does not take the AI\'s time: the request gets the '
        'whole Smart limit from the send', (tester) async {
      // POCO M6 Pro, 2026-12-04: preparing a 4:00 clip took 64-68 s and left
      // the AI 21 s of the 90 s limit, so a split set's Smart caption failed.
      final fixture = _Fixture(
          videoSizeBytes: 20000000,
          storedTiers: {'owner-a': captionTierSmart},
          previewGate: Completer<void>(),
          generatorGate: Completer<RealClipCaptionResult>());
      await tester.pumpWidget(fixture.app());
      await _openAiCard(tester);
      await _reveal(tester, _action);
      await tester.tap(find.byKey(_action));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 70));
      expect(fixture.requests, isEmpty);

      fixture.previewGate!.complete();
      for (var i = 0; i < 20 && fixture.requests.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      final request = fixture.requests.single;
      final sentAt = fixture.requestSentAt!;
      expect(request.clientTimeout, isNotNull);
      expect(request.clientTimeout! <= aiCaptionSmartTimeLimit, isTrue);
      expect(request.clientTimeout! > const Duration(seconds: 89), isTrue,
          reason: 'got ${request.clientTimeout}');

      // Past the old limit from the tap the AI is still writing.
      await tester.pump(const Duration(seconds: 30));
      expect(find.text(aiCaptionBusyMessage), findsNothing);
      expect(find.text(aiCaptionPhoneSlowSmartMessage), findsNothing);

      // requestSentAt is on the zone clock, which has another start time.
      await tester.pump(sentAt
          .add(aiCaptionSmartTimeLimit)
          .subtract(const Duration(milliseconds: 1))
          .difference(clock.now()));
      expect(find.text(aiCaptionBusyMessage), findsNothing);
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(aiCaptionBusyMessage), findsOneWidget);
      expect(find.text(aiCaptionPhoneSlowSmartMessage), findsNothing);
      expect(fixture.requests, hasLength(1));
    });

    testWidgets('the phone-side limit message reads in English',
        (tester) async {
      final fixture = slowPreview();
      await tester.pumpWidget(fixture.app(locale: const Locale('en')));
      await _openAiCard(tester);
      await _reveal(tester, _action);
      await tester.tap(find.byKey(_action));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(aiCaptionSmartTimeLimit);
      await tester.pumpAndSettle();
      expect(
          find.text('Your phone took longer than usual to prepare the clip. '
              'No credits were used this time. Try again or use Standard mode.'),
          findsOneWidget);
      expect(fixture.requests, isEmpty);
    });

    testWidgets(
        'a mode change cancels the running preview and never runs two at once',
        (tester) async {
      final fixture = slowPreview()..previewStopGate = Completer<void>();
      await tester.pumpWidget(fixture.app());
      await _openAiCard(tester);
      expect(fixture.previewStarts, 1);

      await _reveal(tester, _standardChip);
      await tester.tap(find.byKey(_standardChip));
      await tester.pumpAndSettle();
      expect(fixture.previewCancels, 1,
          reason: 'Discarding the Smart preparation stops its encode');

      await _reveal(tester, _smartChip);
      await tester.tap(find.byKey(_smartChip));
      await tester.pumpAndSettle();
      expect(fixture.previewStarts, 1,
          reason: 'The new encode waits until the cancelled one has stopped');

      fixture.previewStopGate!.complete();
      await tester.pumpAndSettle();
      expect(fixture.previewStarts, 2);
      expect(fixture.maxActivePreviews, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(fixture.previewCancels, 2,
          reason: 'Leaving the screen stops the preview too');
      expect(fixture.activePreviews, 0);
    });
  });

  testWidgets('the screen stays on until the caption arrives', (tester) async {
    final gate = Completer<RealClipCaptionResult>();
    final fixture = _Fixture(generatorGate: gate);
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _action);
    await tester.tap(find.byKey(_action));
    await tester.pump(const Duration(milliseconds: 100));
    expect(fixture.requests, hasLength(1));
    expect(PostDeeScreenAwake.activeHolds, 1);
    expect(screenAwakeCalls, [true]);

    gate.complete(_result());
    await tester.pumpAndSettle();

    expect(PostDeeScreenAwake.activeHolds, 0);
    expect(screenAwakeCalls, [true, false]);
  });
}
