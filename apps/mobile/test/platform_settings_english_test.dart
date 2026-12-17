import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_defaults_store.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner, expectVideoEnglishReadable;

const _save = 'uploader-platform-settings-save';
const _cancel = 'uploader-platform-settings-cancel';
const _connections = [
  SocialConnectionResult(
      platform: 'YOUTUBE_SHORTS',
      connected: true,
      connectionId: 'youtube-connection',
      externalAccountId: 'youtube-account',
      displayName: 'ข้อมูลวิดีโอ'),
  SocialConnectionResult(
      platform: 'INSTAGRAM_REELS',
      connected: true,
      connectionId: 'instagram-connection',
      externalAccountId: 'instagram-account',
      displayName: 'ภาพปก'),
  SocialConnectionResult(
      platform: 'FACEBOOK_REELS',
      connected: true,
      connectionId: 'facebook-connection',
      externalAccountId: 'facebook-page',
      displayName: 'เพจลูกค้า · ภาพปก'),
];

class _Defaults implements PlatformPublishDefaultsStore {
  final saved = <PlatformPublishDefaults>[];
  final values = <String, PlatformPublishDefaults>{};

  /// Read for a channel nothing was saved for in this test, as if an earlier
  /// build had remembered it.
  PlatformPublishDefaults? remembered;

  /// Holds every read until completed, as a slow phone storage would.
  Completer<void>? readGate;

  @override
  Future<PlatformPublishDefaults?> load(
      PlatformPublishDefaultsScope scope) async {
    await readGate?.future;
    return values[scope.storageKey] ?? remembered;
  }

  @override
  Future<void> save(
      PlatformPublishDefaultsScope scope, PlatformPublishDefaults defaults,
      {bool Function()? isCurrent}) async {
    if (isCurrent?.call() == false) return;
    saved.add(defaults);
    values[scope.storageKey] = defaults;
  }

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {}
}

/// A TikTok account with Direct Post closed, so the sheet needs no options.
const _tiktok = SocialConnectionResult(
    platform: 'TIKTOK',
    connected: true,
    connectionId: 'tiktok-connection',
    externalAccountId: 'tiktok-account',
    displayName: 'ร้าน TikTok');

class _Fixture extends VideoEnglishFixture {
  _Fixture(
      {super.locale, super.scale, super.dark, this.connections = _connections}) {
    initialVideo = makeVideo('คลิปของลูกค้า.mp4');
  }

  final List<SocialConnectionResult> connections;
  final defaults = _Defaults();
  final posts = <CreatePostRequest>[];
  int uploads = 0;

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      platformPublishDefaultsStore: defaults,
      enableRevenueCatBilling: false,
      initialVideoPath: initialVideo!.path,
      initialVideoName: initialVideo!.name,
      initialVideoSizeBytes: initialVideo!.sizeBytes,
      initialVideoWidth: initialVideo!.width,
      initialVideoHeight: initialVideo!.height,
      initialVideoDurationSeconds: initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => const SubscriptionStatusResult(
          userId: videoEnglishOwner,
          plan: 'PRO',
          status: 'ACTIVE',
          phoneVerified: true,
          requiresPhoneVerification: false,
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: true),
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async {
        connectionReads++;
        return connections;
      },
      loadSocialPublishingReadiness: () async => [
            for (final connection in connections)
              SocialPublishingConnectionReadiness(
                  platform: connection.platform,
                  state: SocialPublishingState.connected,
                  connectionId: connection.connectionId)
          ],
      checkPublishingReadiness: () async {},
      createUpload: (_) async {
        uploads++;
        return const UploadResult(
            id: 'upload',
            videoS3Key: 'uploads/english-settings/video.mp4',
            storageProvider: 'mock');
      },
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        posts.add(request);
        return QueuedPostResult(
            id: 'post',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      });
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  final checkbox = find.descendant(of: finder, matching: find.byType(Checkbox));
  final control = checkbox.evaluate().isEmpty ? finder : checkbox;
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

void _phone(WidgetTester tester, _Fixture fixture) {
  addTearDown(fixture.dispose);
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

Future<void> _mount(WidgetTester tester, _Fixture fixture, String platform,
    {String caption = 'ภาพปก'}) async {
  _phone(tester, fixture);
  await fixture.mount(tester);
  await goToUploaderStep(tester, 1);
  await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')), caption);
  await goToUploaderStep(tester, 2);
  await _tap(tester, 'uploader-platform-$platform');
  await _tap(tester, 'uploader-platform-settings-$platform');
}

/// The stale notice an open sheet shows when the post changed under it.
const _sheetChanged = 'The account or video has changed. Reopen settings.';

/// YouTube's two questions are answered "no" the moment YouTube is chosen
/// (owner decision 2026-12-17), so its settings normally open with nothing
/// missing. They still open unanswered when the seller opens them while this
/// device's remembered settings are being read: that set-up then leaves the
/// open sheet alone, and Save waits for both answers.
Future<void> _mountUnansweredYouTube(
    WidgetTester tester, _Fixture fixture) async {
  _phone(tester, fixture);
  final read = Completer<void>();
  fixture.defaults.readGate = read;
  await fixture.mount(tester);
  await goToUploaderStep(tester, 1);
  await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')), 'ภาพปก');
  await goToUploaderStep(tester, 2);
  await _tap(tester, 'uploader-platform-YOUTUBE_SHORTS');
  // Opened while the read started by choosing YouTube is still pending; the
  // sheet waits for its own read (a spinner, so no pumpAndSettle).
  final settings =
      find.byKey(const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
  await tester.ensureVisible(settings);
  await tester.pumpAndSettle();
  await tester.tap(settings);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.byKey(const ValueKey('uploader-platform-defaults-loading')),
      findsOneWidget);
  read.complete();
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
      findsOneWidget);
  expect(find.text(_sheetChanged), findsNothing);
  expect(_selected('uploader-youtube-made-for-kids-yes'), isFalse);
  expect(_selected('uploader-youtube-made-for-kids-no'), isFalse);
  expect(_selected('uploader-youtube-synthetic-yes'), isFalse);
  expect(_selected('uploader-youtube-synthetic-no'), isFalse);
}

bool _selected(String key) => find
    .descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byIcon(Icons.radio_button_checked_rounded))
    .evaluate()
    .isNotEmpty;

Future<void> _youtubeAnswers(WidgetTester tester) async {
  await _tap(tester, 'uploader-youtube-made-for-kids-yes');
  await _tap(tester, 'uploader-youtube-synthetic-no');
}

Future<void> _title(WidgetTester tester, String text) async {
  if (find
      .byKey(const ValueKey('uploader-youtube-title-edit'))
      .evaluate()
      .isNotEmpty) {
    await _tap(tester, 'uploader-youtube-title-edit');
  }
  final field = find.byKey(const ValueKey('uploader-youtube-title'));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await _tap(tester, _save);
  await goToUploaderStep(tester, 3);
  await _tap(tester, 'publish-review-confirm');
}

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts
          .addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets('YouTube settings use English while account and title stay raw',
      (tester) async {
    final fixture = _Fixture();
    await _mount(tester, fixture, 'YOUTUBE_SHORTS');
    for (final text in [
      'Video details',
      'Title shown on YouTube Shorts',
      'Customize YouTube title',
      // Shown, not chosen: every post goes out public (2026-12-15).
      'Who can view',
      'Public',
      'Anyone can watch. This video may appear in search or recommendations.',
      'Actual visibility depends on your video and YouTube account status. Check the result after publishing.',
      'Audience and content',
      'Is this video made for kids?',
      'Yes',
      'No'
    ]) {
      expect(find.text(text), findsWidgets);
    }
    expect(find.byKey(const ValueKey('uploader-youtube-visibility')),
        findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-platform-settings-sheet')),
            matching: find.text('ข้อมูลวิดีโอ')),
        findsOneWidget);
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-youtube-title-preview')))
            .data,
        'ภาพปก');
    // Both questions were answered "no" when YouTube was chosen (owner
    // decision 2026-12-17), so nothing is missing.
    expect(_selected('uploader-youtube-made-for-kids-no'), isTrue);
    expect(_selected('uploader-youtube-synthetic-no'), isTrue);
    expect(find.text('Indicate whether this YouTube video is made for kids.'),
        findsNothing);
    expect(fixture.defaults.saved, isEmpty);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Instagram settings explain feed cover and optional AI in English',
      (tester) async {
    final fixture = _Fixture();
    await _mount(tester, fixture, 'INSTAGRAM_REELS');
    for (final text in [
      'Reels publishing',
      'Share Reels to feed',
      'Turn off to show only in Reels.',
      'Cover',
      'Change the cover in the “Choose video” step.',
      'AI content disclosure',
      'Not specified (optional)'
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-platform-settings-sheet')),
            matching: find.text('ภาพปก')),
        findsOneWidget);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Every post is published on the Page (owner decision 2026-12-15), so the
  // settings say so instead of offering a Page draft.
  testWidgets('Facebook settings say the clip is published on the Page',
      (tester) async {
    final fixture = _Fixture();
    await _mount(tester, fixture, 'FACEBOOK_REELS');
    for (final text in [
      'Page publishing',
      'Send as Facebook Reels to the Page shown above.',
      'The clip is published on the Page right away. Anyone who sees the Page sees the clip.',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    for (final text in [
      'Save as Page draft',
      'The video is sent to your Facebook Page and uses a post credit. Open Facebook to publish it. This is not a PostDee draft.',
      'Choose Publish to Page or Save as Page draft before saving.'
    ]) {
      expect(find.text(text), findsNothing);
    }
    expect(find.byKey(const ValueKey('uploader-facebook-publish')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-facebook-page-draft')),
        findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-platform-settings-sheet')),
            matching: find.text('เพจลูกค้า · ภาพปก')),
        findsOneWidget);
    // No Page choice blocks Save; the AI answer is optional.
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey(_save)))
            .onPressed,
        isNotNull);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'YouTube title and answers survive locale changes and reach API once',
      (tester) async {
    final fixture = _Fixture();
    await _mount(tester, fixture, 'YOUTUBE_SHORTS');
    await _title(tester, 'ข้อมูลวิดีโอ');
    await _youtubeAnswers(tester);
    final reads = fixture.connectionReads;
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('ผู้ชมและเนื้อหา'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Audience and content'), findsOneWidget);
    expect(fixture.connectionReads, reads);
    expect(fixture.defaults.saved, isEmpty);
    expect(_selected('uploader-youtube-made-for-kids-yes'), isTrue);
    expect(_selected('uploader-youtube-synthetic-no'), isTrue);
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-youtube-title')))
            .controller!
            .text,
        'ข้อมูลวิดีโอ');
    await _submit(tester);
    expect(fixture.posts, hasLength(1));
    // Every post goes out public (owner decision 2026-12-15).
    expect(fixture.posts.single.platformSettings['YOUTUBE_SHORTS'], {
      'title': 'ข้อมูลวิดีโอ',
      'visibility': 'public',
      'madeForKids': true,
      'containsSyntheticMedia': false,
    });
    expect(fixture.uploads, 1);
    // The AI answer is remembered with visibility and audience (2026-11-15).
    expect(fixture.defaults.saved.single.toJson()['values'], {
      'visibility': 'public',
      'madeForKids': true,
      'containsSyntheticMedia': false,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'YouTube validation follows current language without losing input',
      (tester) async {
    final fixture = _Fixture();
    await _mount(tester, fixture, 'YOUTUBE_SHORTS');
    await _title(tester, '<ชื่อลูกค้า>');
    const error =
        'YouTube titles must be 100 characters or fewer and cannot contain < or >.';
    expect(find.text(error), findsWidgets);
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(
        find.text('ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >'),
        findsWidgets);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text(error), findsWidgets);
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-youtube-title')))
            .controller!
            .text,
        '<ชื่อลูกค้า>');
    await _title(tester, '');
    await _tap(tester, 'uploader-youtube-title-reset');
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-youtube-title-preview')))
            .data,
        'ภาพปก');
    expect(fixture.defaults.saved, isEmpty);
    expect(fixture.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('YouTube required answers keep Save disabled until both answered',
      (tester) async {
    final fixture = _Fixture();
    await _mountUnansweredYouTube(tester, fixture);
    expect(find.text('Indicate whether this YouTube video is made for kids.'),
        findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey(_save)))
            .onPressed,
        isNull);
    await _tap(tester, 'uploader-youtube-made-for-kids-no');
    expect(
        find.text(
            'Answer whether this clip has AI-made images or audio that look real.'),
        findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey(_save)))
            .onPressed,
        isNull);
    await _tap(tester, 'uploader-youtube-synthetic-yes');
    // No community-guidelines tick follows (owner decision 2026-11-15).
    expect(find.byKey(const ValueKey('uploader-youtube-guidelines-certified')),
        findsNothing);
    expect(find.textContaining('Community Guidelines'), findsNothing);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey(_save)))
            .onPressed,
        isNotNull);
    await _tap(tester, _cancel);
    expect(fixture.defaults.saved, isEmpty);
    expect(fixture.posts, isEmpty);
  });

  // Found 2026-12-17: the set-up when YouTube is chosen changed the post
  // under a sheet opened before its remembered-settings read finished, so
  // the sheet only said the account or video had changed. It now leaves an
  // open sheet alone.
  testWidgets(
      'YouTube settings opened during the remembered read stay usable and save',
      (tester) async {
    final fixture = _Fixture();
    await _mountUnansweredYouTube(tester, fixture);
    final row =
        find.byKey(const ValueKey('uploader-platform-row-YOUTUBE_SHORTS'));
    expect(find.descendant(of: row, matching: find.text('Settings required')),
        findsOneWidget);
    // "Yes" to both, so they cannot be mistaken for the automatic "no".
    await _tap(tester, 'uploader-youtube-made-for-kids-yes');
    await _tap(tester, 'uploader-youtube-synthetic-yes');
    expect(find.text(_sheetChanged), findsNothing);
    await _tap(tester, _save);
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsNothing);
    expect(find.descendant(of: row, matching: find.text('Public')),
        findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Settings required')),
        findsNothing);
    expect(fixture.defaults.saved.single.toJson()['values'], {
      'visibility': 'public',
      'madeForKids': true,
      'containsSyntheticMedia': true,
    });
    // Opened again, it shows the saved answers.
    await _tap(tester, 'uploader-platform-settings-YOUTUBE_SHORTS');
    expect(_selected('uploader-youtube-made-for-kids-yes'), isTrue);
    expect(_selected('uploader-youtube-synthetic-yes'), isTrue);
    await _tap(tester, _cancel);
    await goToUploaderStep(tester, 3);
    expect(find.text('Made for kids: Yes'), findsOneWidget);
    expect(find.text('AI-made images or audio that look real: Yes'),
        findsOneWidget);
    await _tap(tester, 'publish-review-confirm');
    expect(fixture.posts.single.platformSettings['YOUTUBE_SHORTS'], {
      'title': 'ภาพปก',
      'visibility': 'public',
      'madeForKids': true,
      'containsSyntheticMedia': true,
    });
    expect(fixture.defaults.saved, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  for (final (code, question, help, missing, memory) in [
    (
      'th',
      'คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?',
      'หมายถึงภาพหรือเสียงที่ AI สร้างหรือดัดแปลงให้ดูเหมือนจริง ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ',
      'ตอบว่าคลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม',
      'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่องเนื้อหาสำหรับเด็ก และคำตอบเรื่อง AI ของช่องนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
    ),
    (
      'en',
      'Does this clip have AI-made images or audio that look real?',
      "Images or audio that AI created or changed to look real. Using AI only to write the caption doesn't count.",
      'Answer whether this clip has AI-made images or audio that look real.',
      'This device remembers the made-for-kids answer and the AI answer for this channel. Check the AI answer for every clip.',
    ),
    (
      'vi',
      'Video này có hình ảnh hoặc âm thanh do AI tạo trông như thật không?',
      'Là hình ảnh hoặc âm thanh do AI tạo hoặc chỉnh sửa để trông như thật. Chỉ dùng AI để viết chú thích thì không tính.',
      'Hãy trả lời video này có hình ảnh hoặc âm thanh do AI tạo trông như thật không.',
      'Thiết bị này ghi nhớ câu trả lời về nội dung cho trẻ em và câu trả lời về AI của kênh này. Hãy kiểm tra câu trả lời về AI cho mỗi video.',
    ),
    (
      'tl',
      'May larawan o audio ba sa clip na ito na gawa ng AI at mukhang totoo?',
      'Ito ang mga larawan o audio na ginawa o binago ng AI para magmukhang totoo. Hindi kasama ang paggamit ng AI para lang isulat ang caption.',
      'Sagutin kung may larawan o audio sa clip na ito na gawa ng AI at mukhang totoo.',
      'Tatandaan ng device na ito ang sagot kung para sa bata at ang sagot tungkol sa AI para sa channel na ito. Suriin ang sagot tungkol sa AI sa bawat clip.',
    ),
  ]) {
    testWidgets('YouTube AI question reads in $code without a tick',
        (tester) async {
      final fixture = _Fixture(locale: Locale(code));
      // Unanswered, so the missing-answer line can be read too.
      await _mountUnansweredYouTube(tester, fixture);
      expect(find.text(question), findsOneWidget);
      expect(
          tester
              .widget<Text>(find.descendant(
                  of: find.byKey(const ValueKey('uploader-youtube-synthetic-help')),
                  matching: find.byType(Text)))
              .data,
          help);
      expect(find.text(memory), findsOneWidget);
      expect(find.byKey(const ValueKey('uploader-youtube-guidelines-certified')),
          findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      await _tap(tester, 'uploader-youtube-made-for-kids-no');
      expect(find.text(missing), findsOneWidget);
      await _tap(tester, 'uploader-youtube-synthetic-no');
      expect(find.text(missing), findsNothing);
      expect(
          tester
              .widget<FilledButton>(find.byKey(const ValueKey(_save)))
              .onPressed,
          isNotNull);
      expect(tester.takeException(), isNull);
      await _tap(tester, _cancel);
    });
  }

  // What each channel's settings say they remember (2026-11-15): TikTok
  // nothing, by TikTok's rules; Instagram its feed choice and the AI label;
  // Facebook only the AI label, since every post is published on the Page
  // (2026-12-15).
  for (final (platform, code, memory) in [
    (
      'TIKTOK',
      'th',
      'ตามกฎของ TikTok ต้องตั้งค่าโพสต์ใหม่ทุกคลิป เครื่องนี้จึงไม่จำค่าของ TikTok',
    ),
    (
      'TIKTOK',
      'en',
      "TikTok's rules ask for these settings again on every clip, so this device does not remember them.",
    ),
    (
      'TIKTOK',
      'vi',
      'Theo quy định của TikTok, phải thiết lập lại các cài đặt này cho mỗi video, nên thiết bị này không ghi nhớ chúng.',
    ),
    (
      'TIKTOK',
      'tl',
      'Ayon sa patakaran ng TikTok, kailangang itakda muli ang mga setting na ito sa bawat clip, kaya hindi ito tinatandaan ng device na ito.',
    ),
    (
      'INSTAGRAM_REELS',
      'th',
      'บันทึกแล้วเครื่องนี้จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI ของบัญชีนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
    ),
    (
      'INSTAGRAM_REELS',
      'en',
      'This device remembers sharing to feed and the AI answer for this account. Check the AI answer for every clip.',
    ),
    (
      'INSTAGRAM_REELS',
      'vi',
      'Thiết bị này ghi nhớ tùy chọn chia sẻ lên bảng tin và câu trả lời về AI của tài khoản này. Hãy kiểm tra câu trả lời về AI cho mỗi video.',
    ),
    (
      'INSTAGRAM_REELS',
      'tl',
      'Tatandaan ng device na ito kung ibabahagi sa feed at ang sagot tungkol sa AI para sa account na ito. Suriin ang sagot tungkol sa AI sa bawat clip.',
    ),
    (
      'FACEBOOK_REELS',
      'th',
      'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่อง AI ของเพจนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป',
    ),
    (
      'FACEBOOK_REELS',
      'en',
      'This device remembers the AI answer for this Page. Check the AI answer for every clip.',
    ),
    (
      'FACEBOOK_REELS',
      'vi',
      'Thiết bị này ghi nhớ câu trả lời về AI của Trang này. Hãy kiểm tra câu trả lời về AI cho mỗi video.',
    ),
    (
      'FACEBOOK_REELS',
      'tl',
      'Tatandaan ng device na ito ang sagot tungkol sa AI para sa Page na ito. Suriin ang sagot tungkol sa AI sa bawat clip.',
    ),
  ]) {
    testWidgets('$platform remember line reads in $code', (tester) async {
      final fixture = _Fixture(
          locale: Locale(code), connections: [..._connections, _tiktok]);
      await _mount(tester, fixture, platform);
      expect(
          tester
              .widget<Text>(find.descendant(
                  of: find.byKey(const ValueKey('platform-settings-memory')),
                  matching: find.byType(Text)))
              .data,
          memory);
      expectVideoEnglishReadable(tester, find.text(memory));
      expect(tester.takeException(), isNull);
      await _tap(tester, _cancel);
      expect(fixture.defaults.saved, isEmpty);
    });
  }

  for (final language in ['en', 'th']) {
    testWidgets(
        'YouTube $language title stays readable at 320dp 2x with keyboard',
        (tester) async {
      final fixture = _Fixture(locale: Locale(language), scale: 2);
      await _mount(tester, fixture, 'YOUTUBE_SHORTS');
      await _title(tester, 'ชื่อคลิปของลูกค้า');
      tester.view.physicalSize = const Size(320, 640);
      final field = find.byKey(const ValueKey('uploader-youtube-title'));
      await tester.showKeyboard(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await tester.pumpAndSettle();
      final editable =
          find.descendant(of: field, matching: find.byType(EditableText));
      await Scrollable.ensureVisible(tester.element(editable), alignment: .5);
      final state = tester.state<EditableTextState>(editable);
      final position = TextPosition(
          offset: tester.widget<TextField>(field).controller!.text.length);
      state.bringIntoView(position);
      await tester.pumpAndSettle();
      final caret = state.renderEditable
          .getLocalRectForCaret(position)
          .shift(state.renderEditable.localToGlobal(Offset.zero));
      final scroll = tester
          .getRect(find.byKey(const ValueKey('platform-settings-scroll')));
      expect(caret.top, greaterThanOrEqualTo(scroll.top));
      expect(caret.bottom, lessThanOrEqualTo(scroll.bottom));
      expectVideoEnglishReadable(
          tester,
          find.text(language == 'en'
              ? 'Leave blank to use a title from your caption.'
              : 'เว้นว่างเพื่อใช้ชื่อจากแคปชั่น'));
      await tester.enterText(field, '<ชื่อคลิปของลูกค้า>');
      await tester.pumpAndSettle();
      expectVideoEnglishReadable(
          tester,
          find.descendant(
              of: field,
              matching: find.text(language == 'en'
                  ? 'YouTube titles must be 100 characters or fewer and cannot contain < or >.'
                  : 'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >')));
      expect(tester.widget<TextField>(field).controller!.text,
          '<ชื่อคลิปของลูกค้า>');
      expect(tester.takeException(), isNull);
      expect(fixture.posts, isEmpty);
      expect(fixture.defaults.saved, isEmpty);
    });
  }

  for (final ai in [true, false]) {
    testWidgets('English Instagram sends feed=false with explicit AI=$ai',
        (tester) async {
      final fixture = _Fixture();
      await _mount(tester, fixture, 'INSTAGRAM_REELS');
      await _tap(tester, 'uploader-instagram-share-to-feed');
      await _tap(tester, 'uploader-instagram-ai-${ai ? 'yes' : 'no'}');
      expect(find.text('Clear answer'), findsOneWidget);
      await _submit(tester);
      expect(fixture.posts.single.platformSettings['INSTAGRAM_REELS'],
          {'shareToFeed': false, 'isAiGenerated': ai});
      // The AI label is remembered too (2026-11-15).
      expect(fixture.defaults.saved.single.toJson()['values'],
          {'shareToFeed': false, 'isAiGenerated': ai});
      expect(tester.takeException(), isNull);
    });
  }

  // Every post is published on the Page (owner decision 2026-12-15), also
  // when an older build remembered a Page draft.
  for (final rememberedDraft in [false, true]) {
    testWidgets(
        'English Facebook sends Reels PUBLISH and optional declaration'
        '${rememberedDraft ? ' after a remembered Page draft' : ''}',
        (tester) async {
      final fixture = _Fixture();
      if (rememberedDraft) {
        fixture.defaults.remembered = PlatformPublishDefaults.fromSettings(
            SocialPlatform.facebookReels,
            const PlatformPublishSettings(
                facebookPublishMode: FacebookPublishMode.pageDraft,
                facebookIsAiGenerated: true));
      }
      await _mount(tester, fixture, 'FACEBOOK_REELS');
      // The remembered AI answer loaded with it.
      expect(_selected('uploader-facebook-ai-yes'), rememberedDraft);
      expect(find.byKey(const ValueKey('uploader-facebook-page-draft')),
          findsNothing);
      await _tap(tester, 'uploader-facebook-ai-no');
      await _submit(tester);
      expect(fixture.posts.single.platforms, ['FACEBOOK_REELS']);
      expect(fixture.posts.single.platformSettings['FACEBOOK_REELS'],
          {'publishMode': 'PUBLISH', 'isAiGenerated': false});
      expect(
          fixture.defaults.saved.single.platform, SocialPlatform.facebookReels);
      expect(fixture.defaults.saved.single.toJson()['values'], {
        'mode': 'publish',
        'isAiGenerated': false,
      });
      expect(tester.takeException(), isNull);
    });
  }

  for (final platform in ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
    final prefix = platform == 'INSTAGRAM_REELS' ? 'instagram' : 'facebook';
    testWidgets('English $platform can clear optional AI and cancel edits',
        (tester) async {
      final fixture = _Fixture();
      await _mount(tester, fixture, platform);
      await _tap(tester, 'uploader-$prefix-ai-yes');
      await _tap(tester, 'uploader-$prefix-ai-clear');
      expect(find.text('Not specified (optional)'), findsOneWidget);
      await _tap(tester, _cancel);
      expect(fixture.defaults.saved, isEmpty);
      await _tap(tester, 'uploader-platform-settings-$platform');
      expect(_selected('uploader-$prefix-ai-yes'), isFalse);
      expect(_selected('uploader-$prefix-ai-no'), isFalse);
      // Facebook needs no Page choice before saving (2026-12-15).
      await _submit(tester);
      final sent = fixture.posts.single.platformSettings[platform] as Map;
      expect(sent.containsKey('isAiGenerated'), isFalse);
      if (platform == 'FACEBOOK_REELS') {
        expect(sent['publishMode'], 'PUBLISH');
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final platform in [
    'YOUTUBE_SHORTS',
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS'
  ]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
            'English $platform fits 320dp at ${scale}x above keyboard dark=$dark',
            (tester) async {
          final fixture = _Fixture(scale: scale, dark: dark);
          await _mount(tester, fixture, platform);
          tester.view.physicalSize = const Size(320, 640);
          tester.view.viewInsets = const FakeViewPadding(bottom: 180);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final save = find.byKey(const ValueKey(_save));
          final cancel = find.byKey(const ValueKey(_cancel));
          expect(save.hitTestable(), findsOneWidget);
          expect(cancel.hitTestable(), findsOneWidget);
          expect(tester.getRect(save).bottom, lessThanOrEqualTo(460));
          final last = platform == 'YOUTUBE_SHORTS'
              ? 'uploader-youtube-synthetic-no'
              : 'uploader-${platform == 'INSTAGRAM_REELS' ? 'instagram' : 'facebook'}-ai-no';
          await _tap(tester, last);
          expect(save.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _tap(tester, _cancel);
        });
      }
    }
  }
}
