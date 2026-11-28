import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _pro = SubscriptionStatusResult(
    userId: 'test-user',
    plan: 'PRO',
    status: 'ACTIVE',
    phoneVerified: true,
    requiresPhoneVerification: false,
    canUseFreePostQuota: false,
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: true);

const _saveKey = ValueKey('uploader-platform-settings-save');
const _draftKey = ValueKey('uploader-facebook-page-draft');
const _publishKey = ValueKey('uploader-facebook-publish');
const _noteKey = ValueKey('uploader-platform-note-FACEBOOK_REELS');

const _refusedThai =
    'ตอนนี้ยังเก็บเป็นร่างบนเพจ Facebook ไม่ได้ จึงยังไม่ได้ส่งโพสต์นี้ '
    'เลือกเผยแพร่บนเพจแล้วลองอีกครั้ง';
const _refusedEnglish =
    'Saving as a Facebook Page draft is not available right now, so this post was not sent. Choose Publish to Page and try again.';
const _switchedThai = 'ตอนนี้ยังเก็บเป็นร่างบนเพจไม่ได้ คลิปนี้จะเผยแพร่บนเพจ';
const _switchedEnglish =
    'Saving as a Page draft is not available right now. This video will be published to the Page.';
const _closedThai = 'ตอนนี้ยังเก็บเป็นร่างบนเพจไม่ได้';
const _closedEnglish = 'Saving as a Page draft is not available right now.';

String _copy(String language, String thai, String english) =>
    postDeeTextForLocale(language, thai, english);

void main() {
  late Directory root;
  late File source;
  late AuthSession previous;
  late List<CreatePostRequest> requests;
  var connectionLoads = 0;
  bool? pageDraftEnabled;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'test-user'));
    root = Directory.systemTemp.createTempSync('facebook-page-draft-');
    source = File('${root.path}/source.mp4')..writeAsBytesSync([1, 2, 3]);
    requests = [];
    connectionLoads = 0;
    pageDraftEnabled = null;
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  SocialConnectionResult facebook() {
    final json = <String, Object?>{
      'platform': 'FACEBOOK_REELS',
      'connected': true,
      'connectionId': 'local-facebook',
      'externalAccountId': 'facebook-page',
      'displayName': 'เพจทดสอบ',
      if (pageDraftEnabled != null) 'pageDraftEnabled': pageDraftEnabled,
    };
    return SocialConnectionResult.fromJson(json);
  }

  Widget app(
          {UploaderPostCreator? post,
          String language = 'th',
          PlatformPublishSettings? postAgainSettings}) =>
      MaterialApp(
          locale: Locale(language),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
              body: UploaderScreen(
            initialCaption: postAgainSettings == null ? null : 'Post again clip',
            initialPlatformSettings: postAgainSettings,
            initialPlatformApiValues: postAgainSettings == null
                ? const {}
                : const {'FACEBOOK_REELS'},
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: () async => const [
              SocialPublishingConnectionReadiness(
                  platform: 'FACEBOOK_REELS',
                  state: SocialPublishingState.connected,
                  connectionId: 'local-facebook'),
            ],
            draftStore: TestPublishDraftStore(),
            initialVideoPath: source.path,
            initialVideoName: 'source.mp4',
            initialVideoSizeBytes: 3,
            initialVideoWidth: 720,
            initialVideoHeight: 1280,
            loadSubscription: () async => _pro,
            loadSocialConnections: () async {
              connectionLoads++;
              return [facebook()];
            },
            checkPublishingReadiness: () async {},
            createUpload: (_) async => const UploadResult(
                id: 'upload',
                videoS3Key: 'uploads/ready.mp4',
                storageProvider: 'mock'),
            uploadVideoFile: (_, __) async {},
            createPost: post ??
                (request) async {
                  requests.add(request);
                  return QueuedPostResult(
                      id: 'post',
                      videoS3Key: request.videoS3Key,
                      platforms: request.platforms,
                      status: 'QUEUED');
                },
          )));

  void usePhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    final control = find.byKey(key);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  Future<void> selectFacebook(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await tester.enterText(
        find.byKey(const ValueKey('uploader-caption-field')), 'คลิปทดสอบ');
    await goToUploaderStep(tester, 2);
    await tapKey(tester, const ValueKey('uploader-platform-FACEBOOK_REELS'));
  }

  Future<void> openSettings(WidgetTester tester) =>
      tapKey(tester, const ValueKey('uploader-platform-settings-FACEBOOK_REELS'));

  Future<void> submit(WidgetTester tester) async {
    await goToUploaderStep(tester, 3);
    await tapKey(tester, const ValueKey('publish-review-confirm'));
  }

  test('pageDraftEnabled parses true, false and a missing field', () {
    SocialConnectionResult parse(Map<String, Object?> extra) =>
        SocialConnectionResult.fromJson(
            {'platform': 'FACEBOOK_REELS', 'connected': true, ...extra});
    expect(parse({'pageDraftEnabled': true}).pageDraftEnabled, isTrue);
    expect(parse({'pageDraftEnabled': false}).pageDraftEnabled, isFalse);
    // Older servers never sent the field and always offered Page drafts.
    expect(parse({}).pageDraftEnabled, isTrue);
    // TikTok's own switch keeps failing closed.
    expect(parse({}).directPostEnabled, isFalse);
  });

  testWidgets('Page draft stays offered when the server keeps it on',
      (tester) async {
    usePhoneSize(tester);
    pageDraftEnabled = true;
    await tester.pumpWidget(app());
    await selectFacebook(tester);
    await openSettings(tester);
    expect(find.byKey(_draftKey), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-facebook-page-draft-closed')),
        findsNothing);
    await tapKey(tester, _draftKey);
    await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
    await tapKey(tester, _saveKey);
    await submit(tester);
    expect(requests.single.platformSettings['FACEBOOK_REELS'],
        containsPair('publishMode', 'PAGE_DRAFT'));
  });

  for (final language in ['th', 'en', 'vi', 'tl']) {
    testWidgets('$language: closed Page drafts hide the choice and explain why',
        (tester) async {
      usePhoneSize(tester);
      pageDraftEnabled = false;
      await tester.pumpWidget(app(language: language));
      await selectFacebook(tester);
      await openSettings(tester);
      expect(find.byKey(_draftKey), findsNothing);
      expect(find.byKey(_publishKey), findsOneWidget);
      expect(find.text(_copy(language, _closedThai, _closedEnglish)),
          findsOneWidget);
      if (language != 'th') {
        expect(find.text(_closedThai), findsNothing);
      }
      await tapKey(tester, _publishKey);
      await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
      await tapKey(tester, _saveKey);
      await submit(tester);
      expect(requests.single.platformSettings['FACEBOOK_REELS'],
          containsPair('publishMode', 'PUBLISH'));
    });
  }

  for (final language in ['th', 'en']) {
    testWidgets(
        '$language: a saved Page-draft choice falls back to publishing',
        (tester) async {
      usePhoneSize(tester);
      pageDraftEnabled = false;
      await tester.pumpWidget(app(
          language: language,
          postAgainSettings: const PlatformPublishSettings(
              facebookPublishMode: FacebookPublishMode.pageDraft,
              facebookIsAiGenerated: false)));
      await tester.pumpAndSettle();
      await goToUploaderStep(tester, 2);
      expect(find.byKey(_noteKey), findsOneWidget);
      expect(find.text(_copy(language, _switchedThai, _switchedEnglish)),
          findsOneWidget);
      await openSettings(tester);
      expect(find.byKey(_draftKey), findsNothing);
      await tapKey(tester, _saveKey);
      expect(find.byKey(_noteKey), findsNothing);
      await submit(tester);
      expect(requests.single.platformSettings['FACEBOOK_REELS'],
          containsPair('publishMode', 'PUBLISH'));
    });
  }

  testWidgets('a saved Page-draft choice stays when the field is missing',
      (tester) async {
    usePhoneSize(tester);
    pageDraftEnabled = null;
    await tester.pumpWidget(app(
        postAgainSettings: const PlatformPublishSettings(
            facebookPublishMode: FacebookPublishMode.pageDraft,
            facebookIsAiGenerated: false)));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    expect(find.byKey(_noteKey), findsNothing);
    await submit(tester);
    expect(requests.single.platformSettings['FACEBOOK_REELS'],
        containsPair('publishMode', 'PAGE_DRAFT'));
  });

  for (final language in ['th', 'en', 'vi', 'tl']) {
    testWidgets(
        '$language: an account to reconnect stops the submission with '
        'a reconnect message', (tester) async {
      usePhoneSize(tester);
      pageDraftEnabled = true;
      await tester.pumpWidget(app(
          language: language,
          post: (request) async {
            requests.add(request);
            throw const ApiException('raw provider text',
                statusCode: 409, code: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
          }));
      await selectFacebook(tester);
      await openSettings(tester);
      await tapKey(tester, _publishKey);
      await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
      await tapKey(tester, _saveKey);
      final loadsBefore = connectionLoads;
      await submit(tester);
      expect(requests, hasLength(1));
      expect(find.byKey(const ValueKey('postdee-system-status-sheet')),
          findsOneWidget);
      expect(
          find.text(_copy(
              language,
              'บัญชีที่เลือกต้องเชื่อมต่อใหม่ก่อนโพสต์ เชื่อมต่อบัญชีนี้อีกครั้งในหน้าเชื่อมต่อช่องทาง แล้วลองอีกครั้ง',
              'The chosen account must be connected again before posting. Reconnect it on the Connect channels screen, then try again.')),
          findsWidgets);
      expect(find.textContaining('raw provider text'), findsNothing);
      expect(find.textContaining('SOCIAL_ACCOUNT_RECONNECT_REQUIRED'),
          findsNothing);
      expect(connectionLoads, greaterThan(loadsBefore));
    });
  }

  // Package rules 2026-11-24: a post over the platform's daily limit is
  // refused before anything is queued; the composer names the platform.
  for (final language in ['th', 'en', 'vi', 'tl']) {
    testWidgets(
        '$language: a platform daily-limit refusal names the platform and '
        'its limit', (tester) async {
      usePhoneSize(tester);
      pageDraftEnabled = true;
      await tester.pumpWidget(app(
          language: language,
          post: (request) async {
            requests.add(request);
            throw const ApiException('raw provider text',
                statusCode: 409,
                code: platformDailyLimitReachedCode,
                platformDailyLimit: PlatformDailyLimitDetails(
                    platform: 'FACEBOOK_REELS', limit: 30, accountSet: 1));
          }));
      await selectFacebook(tester);
      await openSettings(tester);
      await tapKey(tester, _publishKey);
      await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
      await tapKey(tester, _saveKey);
      await submit(tester);
      expect(requests, hasLength(1));
      expect(find.byKey(const ValueKey('postdee-system-status-sheet')),
          findsOneWidget);
      expect(
          find.text(_copy(
              language,
              'Facebook Reels โพสต์ได้วันละไม่เกิน 30 โพสต์ต่อบัญชี ตามที่ Facebook กำหนด ลองเลือกเวลาอื่น',
              'Facebook Reels allows up to 30 posts per account each day. Choose another time.')),
          findsWidgets);
      expect(find.textContaining('raw provider text'), findsNothing);
      expect(find.textContaining('PLATFORM_DAILY_LIMIT_REACHED'), findsNothing);
    });
  }

  for (final language in ['th', 'en', 'vi', 'tl']) {
    testWidgets(
        '$language: a refused Page-draft submission explains itself and '
        'moves Facebook to publishing', (tester) async {
      usePhoneSize(tester);
      pageDraftEnabled = true;
      await tester.pumpWidget(app(
          language: language,
          post: (request) async {
            requests.add(request);
            pageDraftEnabled = false;
            throw const ApiException('raw provider text',
                statusCode: 400, code: 'FACEBOOK_PAGE_DRAFT_UNAVAILABLE');
          }));
      await selectFacebook(tester);
      await openSettings(tester);
      await tapKey(tester, _draftKey);
      await tapKey(tester, const ValueKey('uploader-facebook-ai-no'));
      await tapKey(tester, _saveKey);
      final loadsBefore = connectionLoads;
      await submit(tester);
      expect(requests.single.platformSettings['FACEBOOK_REELS'],
          containsPair('publishMode', 'PAGE_DRAFT'));
      expect(find.byKey(const ValueKey('postdee-system-status-sheet')),
          findsOneWidget);
      expect(find.text(_copy(language, _refusedThai, _refusedEnglish)),
          findsWidgets);
      expect(find.textContaining('raw provider text'), findsNothing);
      expect(connectionLoads, greaterThan(loadsBefore));
      await tester.tap(find.text(_copy(language, 'กลับไปตรวจสอบ', 'Go back and check')));
      await tester.pumpAndSettle();
      await goToUploaderStep(tester, 2);
      expect(find.text(_copy(language, _switchedThai, _switchedEnglish)),
          findsOneWidget);
    });
  }
}
