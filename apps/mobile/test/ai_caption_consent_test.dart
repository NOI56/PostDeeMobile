import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/captions/ai_caption_consent.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _action = ValueKey('uploader-ai-generate-button');
const _dialog = ValueKey('ai-caption-consent');

class _MemoryConsentStore implements AiCaptionConsentStore {
  final agreed = <String>{};

  @override
  Future<bool> hasConsent(String ownerUserId) async =>
      agreed.contains(ownerUserId);

  @override
  Future<void> saveConsent(String ownerUserId) async => agreed.add(ownerUserId);

  @override
  Future<void> withdrawConsent(String ownerUserId) async =>
      agreed.remove(ownerUserId);
}

RealClipCaptionResult _generated() => RealClipCaptionResult.fromJson({
      'caption': 'แคปชั่นจากเสียง',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': '',
      'source': {
        'videoS3Key': 'uploads/owner-a/video/clip.mp4',
        'mode': 'AUDIO_ONLY',
        'selectedFrameCount': 0
      },
      'quota': {
        'limit': 50,
        'usedThisMonth': 13,
        'remainingThisMonth': 37,
        'addonRemaining': 0,
        'availableGenerations': 37,
        'usageRefreshPending': false,
      },
    });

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

  Future<({List<CreateUploadRequest> uploads, List<Object> requests})>
      pumpUploader(WidgetTester tester, AiCaptionConsentStore store) async {
    final uploads = <CreateUploadRequest>[];
    final requests = <Object>[];
    final directory = Directory.systemTemp.createTempSync('caption-consent-');
    final video = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() => directory.deleteSync(recursive: true));
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: UploaderScreen(
          aiCaptionConsentStore: store,
          loadCaptionQuota: () async => const CaptionQuotaResult(
              plan: 'STARTER',
              quota: RealClipCaptionQuota(
                  limit: 50,
                  usedThisMonth: 12,
                  remainingThisMonth: 38,
                  addonRemaining: 0,
                  availableGenerations: 38)),
          draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          initialVideoPath: video.path,
          initialVideoName: 'clip.mp4',
          initialVideoSizeBytes: 512,
          initialVideoWidth: 1080,
          initialVideoHeight: 1920,
          loadSocialConnections: () async => const [],
          enableRevenueCatBilling: false,
          loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a',
              plan: 'STARTER',
              status: 'ACTIVE',
              canUseAiCaptions: true,
              canSchedule: true,
              canUseAnalytics: false),
          createUpload: (request) async {
            uploads.add(request);
            return UploadResult(
                id: 'upload-${uploads.length}',
                videoS3Key: 'uploads/owner-a/video/clip.mp4',
                storageProvider: 'mock');
          },
          uploadVideoFile: (_, __) async {},
          generateRealClipCaption: (request) async {
            requests.add(request);
            return _generated();
          },
        ))));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    return (uploads: uploads, requests: requests);
  }

  Future<void> tapGenerate(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(_action), 160,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(find.byKey(_action));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
  }

  testWidgets('declining keeps the clip on the phone', (tester) async {
    final store = _MemoryConsentStore();
    final calls = await pumpUploader(tester, store);

    await tapGenerate(tester);
    expect(find.byKey(_dialog), findsOneWidget);
    expect(find.textContaining('ผู้ให้บริการ AI ภายนอก ซึ่งรวมถึง Google'),
        findsOneWidget);
    expect(find.text('• เสียงจากคลิป'), findsOneWidget);
    expect(calls.uploads, isEmpty);
    expect(calls.requests, isEmpty);

    await tester.tap(find.byKey(const ValueKey('ai-caption-consent-decline')));
    await tester.pumpAndSettle();
    expect(find.byKey(_dialog), findsNothing);
    expect(calls.uploads, isEmpty);
    expect(calls.requests, isEmpty);
    expect(store.agreed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('agreeing once writes the caption and is remembered',
      (tester) async {
    final store = _MemoryConsentStore();
    final calls = await pumpUploader(tester, store);

    await tapGenerate(tester);
    await tester.tap(find.byKey(const ValueKey('ai-caption-consent-agree')));
    await tester.pumpAndSettle();
    expect(store.agreed, {'owner-a'});
    expect(calls.requests, hasLength(1));

    await tapGenerate(tester);
    expect(find.byKey(_dialog), findsNothing);
    expect(calls.requests, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the question links the privacy policy', (tester) async {
    await pumpUploader(tester, _MemoryConsentStore());
    await tapGenerate(tester);

    await tester.tap(find.byKey(const ValueKey('ai-caption-consent-privacy')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
            .document,
        PostDeeLegalDocuments.privacyPolicy);
    expect(tester.takeException(), isNull);
  });

  test('device consent is kept per account', () async {
    SharedPreferences.setMockInitialValues({});
    const store = SharedPreferencesAiCaptionConsentStore();
    expect(await store.hasConsent('owner-a'), isFalse);
    await store.saveConsent('owner-a');
    expect(await store.hasConsent('owner-a'), isTrue);
    expect(await store.hasConsent('owner-b'), isFalse);
    await store.saveConsent('');
    expect(await store.hasConsent(''), isFalse);
  });

  test('withdrawn device consent is forgotten for that account only', () async {
    SharedPreferences.setMockInitialValues({});
    const store = SharedPreferencesAiCaptionConsentStore();
    await store.saveConsent('owner-a');
    await store.saveConsent('owner-b');
    await store.withdrawConsent('owner-a');
    expect(await store.hasConsent('owner-a'), isFalse);
    expect(await store.hasConsent('owner-b'), isTrue);
    await store.withdrawConsent('');
    expect(await store.hasConsent('owner-b'), isTrue);
  });
}
