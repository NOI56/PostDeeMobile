import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/ai_editing/ai_edit_audio_extractor.dart';
import 'package:postdee_mobile/features/ai_editing/ai_edit_visual_proxy_extractor.dart';
import 'package:postdee_mobile/features/captions/caption_tier_store.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _action = ValueKey('uploader-ai-generate-button');
const _smartChip = ValueKey('uploader-ai-caption-tier-smart');
const _standardChip = ValueKey('uploader-ai-caption-tier-standard');

class _MemoryTierStore implements CaptionTierStore {
  _MemoryTierStore([Map<String, String>? initial]) : values = {...?initial};
  final Map<String, String> values;
  @override
  Future<String> load(String ownerUserId) async =>
      values[ownerUserId] ?? captionTierStandard;
  @override
  Future<void> save(String ownerUserId, String tier) async =>
      values[ownerUserId] = tier;
}

RealClipCaptionResult _result({String? tier, String? answeredBy, int charged = 1}) =>
    RealClipCaptionResult.fromJson({
      'caption': 'แคปชั่นจาก AI',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': 'แคปชั่นจาก AI',
      if (tier != null) 'captionTier': tier,
      if (answeredBy != null) 'answeredBy': answeredBy,
      'source': {'videoS3Key': 'uploads/owner-a/clip.mp4', 'mode': 'AUDIO_WITH_FRAMES', 'selectedFrameCount': 1},
      'quota': {'limit': 50, 'usedThisMonth': 12 + charged, 'remainingThisMonth': 38 - charged,
        'addonRemaining': 0, 'availableGenerations': 38 - charged,
        'requestedCredits': 2, 'chargedCredits': charged},
    });

File _tempFile(String name, int size) {
  final directory = Directory.systemTemp.createTempSync('caption-tier-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  return File('${directory.path}/$name')..writeAsBytesSync(List.filled(size, 3));
}

class _Fixture {
  _Fixture({
    this.smartEnabled = true,
    this.videoSizeBytes = 512,
    Map<String, String>? storedTiers,
    this.result,
    this.generatorGate,
    this.previewFails = false,
  }) : tierStore = _MemoryTierStore(storedTiers);

  final bool smartEnabled;
  final int videoSizeBytes;
  final _MemoryTierStore tierStore;
  final RealClipCaptionResult? result;
  final Completer<RealClipCaptionResult>? generatorGate;
  final bool previewFails;
  final uploads = <CreateUploadRequest>[];
  final requests = <GenerateRealClipCaptionRequest>[];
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
            return CaptionQuotaResult(
              plan: 'STARTER',
              smartTierEnabled: smartEnabled,
              quota: const RealClipCaptionQuota(limit: 50, usedThisMonth: 12,
                  remainingThisMonth: 38, addonRemaining: 0, availableGenerations: 38),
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
          loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a', plan: 'STARTER', status: 'ACTIVE',
              canUseAiCaptions: true, canSchedule: true, canUseAnalytics: false),
          extractFrames: (_, {int maxFrames = aiCaptionMaxFrames}) async =>
              [_tempFile('frame_1.jpg', 64)],
          extractCaptionAudio: (_) async {
            audioExtractions++;
            final file = _tempFile('postdee-ai-edit-audio.m4a', 256);
            return AiEditAudioArtifact(file: file, workingDirectory: file.parent);
          },
          extractCaptionVisualProxy: (_) async {
            previewExtractions++;
            if (previewFails) {
              throw const AiEditVisualProxyException(AiEditVisualProxyFailure.ffmpegFailed);
            }
            final file = _tempFile('caption-preview.mp4', 2048);
            return AiEditVisualProxyArtifact(file: file, workingDirectory: file.parent);
          },
          createUpload: (request) async {
            uploads.add(request);
            return UploadResult(
              id: 'upload-${uploads.length}',
              videoS3Key: 'uploads/owner-a/${uploads.length}/${request.fileName}',
              storageProvider: 'mock',
            );
          },
          uploadVideoFile: (_, __) async {},
          generateRealClipCaption: (request) async {
            requests.add(request);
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
  final toggle = find.byKey(const ValueKey('uploader-ai-card-toggle'));
  await tester.scrollUntilVisible(toggle, 160, scrollable: uploaderMainScroll);
  await Scrollable.ensureVisible(tester.element(toggle), alignment: .5);
  await tester.pumpAndSettle();
  final content = find.byKey(const ValueKey('uploader-ai-card-content'), skipOffstage: false);
  if (tester.widget<Offstage>(content).offstage) {
    await tester.tap(toggle);
    await tester.pumpAndSettle();
  }
}

Future<void> _reveal(WidgetTester tester, Key key) async {
  await tester.scrollUntilVisible(find.byKey(key), 200, scrollable: uploaderMainScroll);
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _tapGenerate(WidgetTester tester, {bool settle = true}) async {
  await _reveal(tester, _action);
  await tester.tap(find.byKey(_action));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

String _buttonLabel(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byKey(_action), matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() => previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets('an older server without Smart shows no picker and sends Standard', (tester) async {
    final fixture = _Fixture(smartEnabled: false);
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    expect(find.byKey(_smartChip), findsNothing);
    await _tapGenerate(tester);
    expect(fixture.requests.single.captionTier, captionTierStandard);
    expect(fixture.requests.single.toJson().containsKey('captionTier'), isFalse);
    expect(fixture.requests.single.expectedCredits, 1);
  });

  testWidgets('choosing Smart doubles the shown price, sends the tier and is remembered', (tester) async {
    final fixture = _Fixture(result: _result(tier: captionTierSmart, answeredBy: 'primary', charged: 2));
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    await tester.tap(find.byKey(_smartChip));
    await tester.pumpAndSettle();
    expect(fixture.tierStore.values['owner-a'], captionTierSmart);
    expect(_buttonLabel(tester), contains('2 เครดิต'));
    expect(find.textContaining('ไม่เกิน 1 นาที'), findsOneWidget);
    await _tapGenerate(tester);
    final request = fixture.requests.single;
    expect(request.captionTier, captionTierSmart);
    expect(request.toJson()['captionTier'], 'smart');
    expect(request.expectedCredits, 2);
    expect(request.selectedFrameKeys, hasLength(1));
  });

  testWidgets('the remembered Smart choice loads for the same account', (tester) async {
    final fixture = _Fixture(storedTiers: {'owner-a': captionTierSmart});
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    expect(tester.widget<ChoiceChip>(find.byKey(_smartChip)).selected, isTrue);
    expect(tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isFalse);
  });

  testWidgets('Smart on a large clip sends the 480p preview video with frames, Standard sends audio', (tester) async {
    final smart = _Fixture(videoSizeBytes: 20000000, storedTiers: {'owner-a': captionTierSmart});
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

  testWidgets('a failed Smart preview sends nothing and offers Standard instead', (tester) async {
    final fixture = _Fixture(videoSizeBytes: 20000000, previewFails: true,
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
    expect(tester.widget<ChoiceChip>(find.byKey(_standardChip)).selected, isTrue);
    expect(fixture.tierStore.values['owner-a'], captionTierStandard);
    expect(find.text(aiCaptionSmartPreviewFailedMessage), findsNothing);
  });

  testWidgets('Smart answered by the backup says which AI wrote it and keeps the Smart price', (tester) async {
    final fixture = _Fixture(storedTiers: {'owner-a': captionTierSmart},
        result: _result(tier: captionTierSmart, answeredBy: 'backup', charged: 2));
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _tapGenerate(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    await _openAiCard(tester);
    expect(find.text(aiCaptionSmartBackupMessage), findsOneWidget);
  });

  for (final (tier, limit) in [
    (captionTierStandard, aiCaptionStandardTimeLimit),
    (captionTierSmart, aiCaptionSmartTimeLimit),
  ]) {
    testWidgets('$tier ends at its ${limit.inSeconds}-second limit with no credits used', (tester) async {
      final gate = Completer<RealClipCaptionResult>();
      final fixture = _Fixture(generatorGate: gate, storedTiers: {'owner-a': tier});
      await tester.pumpWidget(fixture.app());
      await _openAiCard(tester);
      await _tapGenerate(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(fixture.requests, hasLength(1));
      final loadsBefore = fixture.quotaLoads;
      await tester.pump(limit - const Duration(seconds: 2));
      expect(find.text(aiCaptionBusyMessage), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text(aiCaptionBusyMessage), findsOneWidget);
      expect(fixture.quotaLoads, greaterThan(loadsBefore));
      // The request was told how long it may still wait.
      expect(fixture.requests.single.clientTimeout, isNotNull);
      expect(fixture.requests.single.clientTimeout! <= limit, isTrue);
    });
  }

  testWidgets('English shows the mode picker and the time-limit message', (tester) async {
    final fixture = _Fixture(generatorGate: Completer<RealClipCaptionResult>());
    await tester.pumpWidget(fixture.app(locale: const Locale('en')));
    await _openAiCard(tester);
    await _reveal(tester, _smartChip);
    expect(find.text('Standard · 1 credit/channel'), findsOneWidget);
    expect(find.text('Smart · 2 credits/channel'), findsOneWidget);
    await _tapGenerate(tester, settle: false);
    await tester.pump(aiCaptionStandardTimeLimit + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('AI is busy right now. Your text is unchanged. Try again — no credits used.'),
        findsOneWidget);
  });
}
