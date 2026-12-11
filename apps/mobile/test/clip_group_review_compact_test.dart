import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_parts.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_submission.dart';
import 'package:postdee_mobile/features/uploader/clip_split_localizations.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_schedule_panel.dart';
// Replaces video_player's native platform implementation for these tests.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;

/// Wednesday 11 Nov 2026, 10:00 device time.
final _now = DateTime(2026, 11, 11, 10);

Finder _key(String value) => find.byKey(ValueKey(value));

String _thaiTime(DateTime value) =>
    postDeeDateTime(value, languageCode: 'th', now: _now);

class _Harness {
  _Harness({
    required this.group,
    required this.drafts,
    required this.quota,
  });

  ClipGroupDraft group;
  final Map<String, PublishDraft> drafts;
  final SubscriptionStatusResult quota;
  final controller = ClipGroupReviewController();
  ClipGroupDraft? submitted;
  DateTime? pickedDate;
  var saves = 0;
  var platformEdits = 0;

  List<DateTime?> get times =>
      [for (final item in group.items) item.scheduledAt?.toLocal()];
}

SubscriptionStatusResult _quota(String plan) => SubscriptionStatusResult(
    userId: 'owner',
    plan: plan,
    status: 'ACTIVE',
    availablePostUnits: 100,
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: false);

Future<_Harness> _mount(
  WidgetTester tester, {
  int parts = 3,
  Set<int> accepted = const {},
  ClipGroupDeliveryMode mode = ClipGroupDeliveryMode.scheduled,
  String plan = 'PRO',
  Locale locale = const Locale('th'),
  Size size = const Size(800, 2400),
  double textScale = 1,
  Map<int, DateTime> scheduled = const {},
  bool realPreview = false,
  Map<int, Set<String>> partPlatforms = const {},
  PlatformPublishSettings settings = const PlatformPublishSettings(
      facebookPublishMode: FacebookPublishMode.publish),
  DateTime Function()? now,
}) async {
  final sessions = PostDeeAuthSessionStore.instance;
  final previous = sessions.session;
  sessions.signIn(AuthSession.authenticated(userId: 'owner', idToken: 'token'));
  addTearDown(
      () => previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final platforms = {'FACEBOOK_REELS', 'INSTAGRAM_REELS'};
  final group = ClipGroupDraft(
      id: 'group',
      ownerUserId: 'owner',
      sourceDraftId: 'source',
      title: 'clip.mp4',
      sharedCaption: 'Caption',
      deliveryMode: mode,
      createdAt: _now,
      updatedAt: _now,
      items: [
        for (var index = 0; index < parts; index++)
          ClipGroupItem(
              draftId: 'part-$index',
              index: index,
              sourceStartSeconds: index * 60,
              sourceEndSeconds: (index + 1) * 60,
              platformApiValues: partPlatforms[index] ?? platforms,
              scheduledAt: scheduled[index]?.toUtc(),
              acceptedPostId: accepted.contains(index) ? 'post-$index' : null,
              acceptedPostStatus: accepted.contains(index) ? 'QUEUED' : null,
              acceptedScheduledAt: accepted.contains(index)
                  ? _now.add(const Duration(hours: 2)).toUtc()
                  : null)
      ]);
  final drafts = {
    for (final item in group.items)
      // An accepted child draft is deleted after its receipt is written.
      if (!item.isAccepted)
        item.draftId: PublishDraft(
            version: publishDraftManifestVersion,
            id: item.draftId,
            ownerUserId: 'owner',
            submissionRequestId: 'submit-${item.draftId}',
            createdAt: _now,
            updatedAt: _now,
            videoPath: '/${item.draftId}.mp4',
            videoName: 'clip.mp4',
            videoSizeBytes: 1,
            caption: 'Caption',
            captionNeedsReview: false,
            aiGuidance: '',
            watermarkEnabled: false,
            platformApiValues: item.platformApiValues,
            platformSettings: settings,
            clipGroupId: 'group')
  };
  final harness = _Harness(group: group, drafts: drafts, quota: _quota(plan));
  addTearDown(harness.controller.dispose);
  await tester.pumpWidget(MaterialApp(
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
      data: MediaQuery.of(context).copyWith(
          disableAnimations: true, textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: ClipGroupReviewScreen(
          embeddedInWizard: true,
          controller: harness.controller,
          initialGroup: group,
          draftsById: drafts,
          ownerSession: sessions.captureSession(),
          connectionDisplayNames: const {
            SocialPlatform.facebookReels: 'Shop page',
            SocialPlatform.instagramReels: 'shop.ig',
            SocialPlatform.youtubeShorts: 'Shop channel',
          },
          onEditPlatforms: () => harness.platformEdits++,
          now: now ?? () => _now,
          loadSubscription: () async => harness.quota,
          loadPostQuota: () async => harness.quota,
          pickDate: (_, initial, first, last) async =>
              harness.pickedDate ?? initial,
          pickTime: (_, initial, date) async =>
              const TimeOfDay(hour: 20, minute: 45),
          onSaveGroup: (value) async {
            harness.saves++;
            return harness.group =
                value.copyWith(revision: harness.group.revision + 1);
          },
          onSaveCaption: (draft, _) async => draft,
          previewClip: realPreview ? null : (_) async {},
          onEditClip: (draft, _) async => draft,
          onReloadGroup: () async => harness.group,
          onSubmit: (value, _) async {
            harness.submitted = value;
            return ClipGroupSubmissionResult(
                group: value, completed: 0, remaining: value.items.length);
          },
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return harness;
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = _key(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _rowTime(WidgetTester tester, String id) =>
    tester.widget<Text>(_key('clip-group-part-row-$id-time')).data!;

FilledButton _button(WidgetTester tester, String key) =>
    tester.widget<FilledButton>(_key(key));

/// Commits the review's latest state through its normal save path.
Future<void> _save(WidgetTester tester, _Harness harness) async {
  expect(await harness.controller.save(), isTrue);
  await tester.pumpAndSettle();
}

/// The channel list header, caption label, preview button and scheduled
/// confirm words of a 3-part set in each translated language.
const _translatedReview = {
  'en': ('Post to 2 channels', 'Caption', 'Preview', 'Confirm and schedule 3 parts'),
  'vi': ('Đăng lên 2 kênh', 'Chú thích', 'Xem trước', 'Xác nhận lên lịch 3 phần'),
  'tl': ('I-post sa 2 channel', 'Caption', 'Preview',
      'Kumpirmahin at i-iskedyul ang 3 bahagi'),
};

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('clipGroupSpacedScheduleTimes', () {
    final first = DateTime(2026, 11, 12, 9, 30);

    test('spaces parts by hours from the first instant', () {
      final times = clipGroupSpacedScheduleTimes(
          first: first.toUtc(),
          spacing: ClipGroupScheduleSpacing.everyThreeHours,
          count: 3);
      expect(times.map((time) => time.isUtc), everyElement(isTrue));
      expect(times.map((time) => time.toLocal()), [
        first,
        DateTime(2026, 11, 12, 12, 30),
        DateTime(2026, 11, 12, 15, 30),
      ]);
    });

    test('spaces parts by calendar days at the same wall-clock time', () {
      final times = clipGroupSpacedScheduleTimes(
          first: first.toUtc(),
          spacing: ClipGroupScheduleSpacing.everyTwoDays,
          count: 3);
      expect(times.map((time) => time.toLocal()), [
        first,
        DateTime(2026, 11, 14, 9, 30),
        DateTime(2026, 11, 16, 9, 30),
      ]);
      expect(
          clipGroupSpacedScheduleTimes(
                  first: first.toUtc(),
                  spacing: ClipGroupScheduleSpacing.everyDay,
                  count: 2)
              .map((time) => time.toLocal()),
          [first, DateTime(2026, 11, 13, 9, 30)]);
      expect(
          clipGroupSpacedScheduleTimes(
                  first: first.toUtc(),
                  spacing: ClipGroupScheduleSpacing.everyHour,
                  count: 2)
              .map((time) => time.toLocal()),
          [first, DateTime(2026, 11, 12, 10, 30)]);
    });
  });

  testWidgets('each part looks like a single post clip, with one channel list',
      (tester) async {
    final harness = await _mount(tester,
        parts: 3,
        mode: ClipGroupDeliveryMode.immediate,
        size: const Size(390, 2400));
    expect(_key('clip-group-embedded-review'), findsOneWidget);
    // The part's full summary stays in its sheet.
    expect(find.byType(PublishReviewSummary), findsNothing);
    // Only the set's own timing card; parts carry no panel each.
    expect(find.byType(PublishSchedulePanel), findsOneWidget);
    expect(_key('clip-group-schedule-panel'), findsOneWidget);
    expect(_key('clip-group-mode-immediate'), findsOneWidget);
    expect(_key('clip-group-mode-scheduled'), findsOneWidget);
    for (var index = 0; index < 3; index++) {
      final id = 'part-$index';
      final part = _key('clip-group-part-$id');
      expect(part, findsOneWidget);
      final header = _key('clip-group-part-row-$id');
      expect(find.descendant(of: header, matching: find.text('ตอน ${index + 1}/3')),
          findsOneWidget);
      expect(find.descendant(of: header, matching: find.byIcon(Icons.chevron_right)),
          findsOneWidget);
      expect(_rowTime(tester, id), 'โพสต์เลย');
      // The clip's picture with "พรีวิว", like a single post.
      expect(find.descendant(of: part, matching: find.byType(PublishReviewThumbnail)),
          findsOneWidget);
      expect(tester.getSize(_key('clip-group-part-thumbnail-$id')),
          const Size(88, 120));
      expect(find.descendant(
              of: _key('clip-group-part-preview-$id'),
              matching: find.text('พรีวิว')),
          findsOneWidget);
      // Its caption exactly as it posts (no number added since 2026-12-11),
      // and where it sits in the clip.
      expect(find.descendant(of: part, matching: find.text('แคปชั่น')),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('clip-group-part-caption-$id'),
              matching: find.text('Caption')),
          findsOneWidget);
      expect(tester.widget<Text>(_key('clip-group-part-range-$id')).data,
          '${formatClipSplitTime(index * 60)}–${formatClipSplitTime((index + 1) * 60)}');
      // Every part goes to the same channels, named once below.
      expect(_key('clip-group-part-platforms-$id'), findsNothing);
      expect(_key('clip-group-part-youtube-title-$id'), findsNothing);
    }
    final channels = _key('clip-group-channel-list');
    expect(channels, findsOneWidget);
    expect(find.descendant(of: channels, matching: find.text('โพสต์ไปยัง 2 ช่องทาง')),
        findsOneWidget);
    expect(find.descendant(of: channels, matching: find.byType(SocialPlatformLogo)),
        findsNWidgets(2));
    expect(find.text('Shop page'), findsOneWidget);
    expect(find.text('shop.ig'), findsOneWidget);
    expect(find.text('เผยแพร่บนเพจ'), findsOneWidget);
    expect(_key('publish-review-unknown-outcome'), findsNothing);
    expect(_key('publish-review-youtube-notice'), findsNothing);
    // The channel list sits under the parts.
    expect(tester.getTopLeft(channels).dy,
        greaterThan(tester.getBottomLeft(_key('clip-group-part-part-2')).dy));
    // Immediate mode has nothing to fill.
    expect(_key('clip-group-set-time'), findsNothing);
    expect(harness.controller.confirmLabel, 'ยืนยันส่ง 3 ตอน');

    await _tap(tester, 'publish-review-edit-platforms');
    expect(harness.platformEdits, 1);
    expect(harness.saves, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('parts going to different channels carry their own logos',
      (tester) async {
    await _mount(tester,
        parts: 2,
        mode: ClipGroupDeliveryMode.immediate,
        size: const Size(390, 2400),
        partPlatforms: {
          0: {'FACEBOOK_REELS', 'INSTAGRAM_REELS', 'YOUTUBE_SHORTS'},
          1: {'FACEBOOK_REELS', 'INSTAGRAM_REELS'},
        });
    expect(
        find.descendant(
            of: _key('clip-group-part-platforms-part-0'),
            matching: find.byType(SocialPlatformLogo)),
        findsNWidgets(3));
    expect(
        find.descendant(
            of: _key('clip-group-part-platforms-part-1'),
            matching: find.byType(SocialPlatformLogo)),
        findsNWidgets(2));
    // Each part names its own YouTube title; the shared list does not.
    expect(tester.widget<Text>(_key('clip-group-part-youtube-title-part-0')).data,
        'ชื่อวิดีโอ: Caption');
    expect(_key('clip-group-part-youtube-title-part-1'), findsNothing);
    final channels = _key('clip-group-channel-list');
    expect(find.descendant(of: channels, matching: find.text('โพสต์ไปยัง 3 ช่องทาง')),
        findsOneWidget);
    expect(find.descendant(of: channels, matching: find.textContaining('ชื่อวิดีโอ')),
        findsNothing);
    expect(find.text('Shop channel'), findsOneWidget);
    expect(_key('publish-review-youtube-notice'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('separate captions show under each part with their channel',
      (tester) async {
    await _mount(tester,
        parts: 2,
        mode: ClipGroupDeliveryMode.immediate,
        size: const Size(390, 2400),
        settings: const PlatformPublishSettings(
            facebookPublishMode: FacebookPublishMode.publish,
            usePlatformCaptions: true,
            platformCaptions: {
              SocialPlatform.facebookReels: 'Facebook words',
              SocialPlatform.instagramReels: 'Instagram words',
            }));
    expect(_key('clip-group-part-caption-part-0'), findsNothing);
    // Each part shows exactly what it posts: nothing is added in front
    // (the "(1/2)" numbers ended on 2026-12-11).
    expect(
        find.descendant(
            of: _key('clip-group-part-caption-part-0-FACEBOOK_REELS'),
            matching: find.text('Facebook words')),
        findsOneWidget);
    expect(
        find.descendant(
            of: _key('clip-group-part-caption-part-1-INSTAGRAM_REELS'),
            matching: find.text('Instagram words')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the preview under a part plays that part', (tester) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    final platform = PreviewEnglishPlatform();
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    await _mount(tester, realPreview: true);
    await _tap(tester, 'clip-group-part-preview-part-1');
    final screen =
        tester.widget<PostVideoPreviewScreen>(find.byType(PostVideoPreviewScreen));
    expect(screen.videoFile!.path, '/part-1.mp4');
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byType(PostVideoPreviewScreen), findsNothing);

    // The picture opens the same preview.
    await _tap(tester, 'clip-group-part-thumbnail-part-0');
    expect(
        tester
            .widget<PostVideoPreviewScreen>(find.byType(PostVideoPreviewScreen))
            .videoFile!
            .path,
        '/part-0.mp4');
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a part PostDee received shows no caption or preview',
      (tester) async {
    await _mount(tester, accepted: {0}, mode: ClipGroupDeliveryMode.immediate);
    expect(find.descendant(
            of: _key('clip-group-part-part-0'), matching: find.text('แคปชั่น')),
        findsNothing);
    expect(
        tester
            .widget<TextButton>(_key('clip-group-part-preview-part-0'))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<TextButton>(_key('clip-group-part-preview-part-1'))
            .onPressed,
        isNotNull);
    // Only the two parts still to send are counted.
    expect(find.descendant(
            of: _key('clip-group-channel-list'),
            matching: find.text('โพสต์ไปยัง 2 ช่องทาง')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening a part shows its schedule and summary in a sheet',
      (tester) async {
    final harness = await _mount(tester);
    expect(_rowTime(tester, 'part-1'), 'ยังไม่ได้เลือกเวลา');
    await _tap(tester, 'clip-group-part-row-part-1');
    expect(_key('clip-group-part-sheet'), findsOneWidget);
    final sheet = _key('clip-group-part-sheet');
    expect(find.descendant(of: sheet, matching: find.text('ตอน 2/3')),
        findsOneWidget);
    expect(_key('clip-group-schedule-panel-part-1'), findsOneWidget);
    expect(_key('clip-group-publish-summary-part-1'), findsOneWidget);
    expect(_key('clip-group-cover-part-1'), findsOneWidget);
    expect(_key('clip-group-preview-part-1'), findsOneWidget);
    expect(_key('clip-group-schedule-panel-part-0'), findsNothing);

    await _tap(tester, 'clip-group-part-1-schedule-day-tomorrow');
    await _tap(tester, 'clip-group-part-1-schedule-time-1830');
    // The open sheet follows the edit without being reopened.
    final panel = tester
        .widget<PublishSchedulePanel>(_key('clip-group-schedule-panel-part-1'));
    expect(panel.selectedDate, DateTime(2026, 11, 12));
    expect(panel.selectedTime, const TimeOfDay(hour: 18, minute: 30));
    await _tap(tester, 'clip-group-part-sheet-done');
    expect(_key('clip-group-part-sheet'), findsNothing);

    final expected = DateTime(2026, 11, 12, 18, 30);
    expect(_rowTime(tester, 'part-1'), _thaiTime(expected));
    expect(_rowTime(tester, 'part-1'), '12 พ.ย. · 18:30');
    expect(_rowTime(tester, 'part-0'), 'ยังไม่ได้เลือกเวลา');
    await _save(tester, harness);
    expect(harness.times, [null, expected, null]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a part plays in the same full-screen look as the review preview',
      (tester) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    final platform = PreviewEnglishPlatform();
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    await _mount(tester, realPreview: true);
    await _tap(tester, 'clip-group-part-row-part-1');
    await _tap(tester, 'clip-group-preview-part-1');
    final screen =
        tester.widget<PostVideoPreviewScreen>(find.byType(PostVideoPreviewScreen));
    expect(screen.videoFile!.path, '/part-1.mp4');
    expect(screen.ownerSession, isNotNull);
    final preview = screen.postPreview!;
    expect(preview.caption, 'Caption');
    expect(preview.channels.map((channel) => channel.platform),
        [SocialPlatform.instagramReels, SocialPlatform.facebookReels]);
    expect(preview.channels.map((channel) => channel.displayName),
        ['shop.ig', 'Shop page']);
    expect(_key('post-video-preview-immersive'), findsOneWidget);
    expect(find.text('shop.ig'), findsOneWidget);
    expect(_key('preview-platform-INSTAGRAM_REELS'), findsNothing);
    expect(platform.played, isEmpty);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byType(PostVideoPreviewScreen), findsNothing);
    expect(platform.disposeCounts[1], 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accepted parts keep their state and open read-only',
      (tester) async {
    await _mount(tester, accepted: {0});
    final row = _key('clip-group-part-row-part-0');
    expect(
        find.descendant(
            of: row, matching: find.text('PostDee รับแล้ว ไม่ต้องส่งอีก')),
        findsOneWidget);
    expect(_rowTime(tester, 'part-0'),
        _thaiTime(_now.add(const Duration(hours: 2))));
    await _tap(tester, 'clip-group-part-row-part-0');
    expect(_key('clip-group-part-sheet'), findsOneWidget);
    expect(_key('clip-group-schedule-panel-part-0'), findsNothing);
    expect(
        find.descendant(
            of: _key('clip-group-part-sheet'),
            matching: find.text('PostDee รับแล้ว ไม่ต้องส่งอีก')),
        findsWidgets);
    expect(find.byType(PublishSchedulePanel), findsOneWidget,
        reason: 'only the set timing card under the sheet');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the whole-set helper fills editable parts in order and skips accepted parts',
      (tester) async {
    final harness = await _mount(tester, parts: 4, accepted: {0});
    expect(_key('clip-group-set-time'), findsOneWidget);
    await _tap(tester, 'clip-group-set-time');
    final sheet = _key('clip-group-set-time-sheet');
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('ตั้งเวลาทั้งชุด')),
        findsOneWidget);
    expect(_button(tester, 'clip-group-set-time-confirm').onPressed, isNotNull,
        reason: 'starts from tomorrow at 09:00, every day');

    await _tap(tester, 'clip-group-set-time-schedule-day-tomorrow');
    await _tap(tester, 'clip-group-set-time-schedule-time-1200');
    await _tap(tester, 'clip-group-set-time-spacing-everyDay');
    final expected = [
      DateTime(2026, 11, 12, 12),
      DateTime(2026, 11, 13, 12),
      DateTime(2026, 11, 14, 12),
    ];
    for (var index = 0; index < 3; index++) {
      expect(
          find.descendant(
              of: _key('clip-group-set-time-preview-$index'),
              matching: find.text(_thaiTime(expected[index]))),
          findsOneWidget);
    }
    expect(find.text('ใช้กับ 3 ตอน'), findsOneWidget);
    await _tap(tester, 'clip-group-set-time-confirm');
    expect(sheet, findsNothing);

    expect(_rowTime(tester, 'part-0'),
        _thaiTime(_now.add(const Duration(hours: 2))));
    for (var index = 0; index < 3; index++) {
      expect(_rowTime(tester, 'part-${index + 1}'), _thaiTime(expected[index]));
    }
    await _save(tester, harness);
    expect(harness.group.items.first.scheduledAt, isNull);
    expect(harness.group.items.first.isAccepted, isTrue);
    expect(harness.times.skip(1), expected);

    // Any single part can still be changed afterwards.
    await _tap(tester, 'clip-group-part-row-part-2');
    await _tap(tester, 'clip-group-part-2-schedule-time-1830');
    await _tap(tester, 'clip-group-part-sheet-done');
    await _save(tester, harness);
    expect(harness.times.skip(1), [
      expected[0],
      DateTime(2026, 11, 13, 18, 30),
      expected[2],
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the whole-set helper respects the plan schedule window',
      (tester) async {
    final harness = await _mount(tester, parts: 4, plan: 'STARTER');
    // Starter: 10 days from 2026-11-11 10:00. The first part fits, the
    // last one (every two days) does not.
    harness.pickedDate = DateTime(2026, 11, 17);
    await _tap(tester, 'clip-group-set-time');
    await _tap(tester, 'clip-group-set-time-schedule-day-custom');
    await _tap(tester, 'clip-group-set-time-schedule-time-1200');
    await _tap(tester, 'clip-group-set-time-spacing-everyTwoDays');
    expect(_key('clip-group-set-time-error'), findsOneWidget);
    expect(
        find.text(
            'ตอนสุดท้ายเกินช่วงตั้งเวลาล่วงหน้า 10 วัน ลองเริ่มเร็วขึ้นหรือลดระยะห่าง'),
        findsOneWidget);
    expect(_button(tester, 'clip-group-set-time-confirm').onPressed, isNull);

    await _tap(tester, 'clip-group-set-time-spacing-everyHour');
    expect(_key('clip-group-set-time-error'), findsNothing);
    expect(_button(tester, 'clip-group-set-time-confirm').onPressed, isNotNull);
    await _tap(tester, 'clip-group-set-time-confirm');
    await _save(tester, harness);
    expect(harness.times, [
      DateTime(2026, 11, 17, 12),
      DateTime(2026, 11, 17, 13),
      DateTime(2026, 11, 17, 14),
      DateTime(2026, 11, 17, 15),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('today with no time left says so, not the plan limit',
      (tester) async {
    final harness = await _mount(tester,
        now: () => DateTime(2026, 11, 11, 23, 57));
    await _tap(tester, 'clip-group-part-row-part-1');
    await _tap(tester, 'clip-group-part-1-schedule-day-today');
    expect(
        tester
            .widget<Text>(_key('clip-group-part-sheet-error'))
            .data,
        'วันนี้ไม่มีเวลาเหลือสำหรับตั้งโพสต์ เลือกโพสต์เลยหรือวันใหม่');
    await _tap(tester, 'clip-group-part-sheet-done');
    await _save(tester, harness);
    expect(harness.times, [null, null, null]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the whole-set helper moves a start time past the last allowed day to '
      'the latest allowed one', (tester) async {
    final harness = await _mount(tester, plan: 'STARTER');
    // Starter: 10 days from 2026-11-11 10:00, so 21 Nov ends at 10:00.
    harness.pickedDate = DateTime(2026, 11, 21);
    await _tap(tester, 'clip-group-set-time');
    await _tap(tester, 'clip-group-set-time-schedule-day-tomorrow');
    await _tap(tester, 'clip-group-set-time-schedule-time-1830');
    await _tap(tester, 'clip-group-set-time-schedule-day-custom');
    final panel = tester.widget<PublishSchedulePanel>(find.descendant(
        of: _key('clip-group-set-time-sheet'),
        matching: find.byType(PublishSchedulePanel)));
    expect(panel.selectedDate, DateTime(2026, 11, 21));
    expect(panel.selectedTime, const TimeOfDay(hour: 10, minute: 0));
    await _tap(tester, 'clip-group-set-time-spacing-everyHour');
    // The first part fits; the later ones are past the window.
    expect(
        find.text(
            'ตอนสุดท้ายเกินช่วงตั้งเวลาล่วงหน้า 10 วัน ลองเริ่มเร็วขึ้นหรือลดระยะห่าง'),
        findsOneWidget);
    expect(
        find.text('ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 10 วัน กรุณาเลือกเวลาใหม่'),
        findsNothing);
    // A later start time picked by hand is refused for the first part too.
    await _tap(tester, 'clip-group-set-time-schedule-time-1200');
    expect(
        find.text('ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 10 วัน กรุณาเลือกเวลาใหม่'),
        findsOneWidget);
    await _tap(tester, 'clip-group-set-time-close');
    await _save(tester, harness);
    expect(harness.times, [null, null, null]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the whole-set helper refuses a start time in the past',
      (tester) async {
    final harness = await _mount(tester);
    await _tap(tester, 'clip-group-set-time');
    await _tap(tester, 'clip-group-set-time-schedule-day-today');
    await _tap(tester, 'clip-group-set-time-schedule-time-0900');
    expect(_key('clip-group-set-time-error'), findsOneWidget);
    expect(find.text('เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต'), findsOneWidget);
    expect(_button(tester, 'clip-group-set-time-confirm').onPressed, isNull);
    await _tap(tester, 'clip-group-set-time-close');
    expect(_key('clip-group-set-time-sheet'), findsNothing);
    await _save(tester, harness);
    expect(harness.times, [null, null, null]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the helper is hidden when fewer than two parts can change',
      (tester) async {
    await _mount(tester, parts: 2, accepted: {0});
    expect(_key('clip-group-mode-scheduled'), findsOneWidget);
    expect(_key('clip-group-set-time'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirming submits each part with the time its row shows',
      (tester) async {
    final harness = await _mount(tester, parts: 3);
    await _tap(tester, 'clip-group-set-time');
    await _tap(tester, 'clip-group-set-time-schedule-day-tomorrow');
    await _tap(tester, 'clip-group-set-time-schedule-time-1830');
    await _tap(tester, 'clip-group-set-time-spacing-everyThreeHours');
    await _tap(tester, 'clip-group-set-time-confirm');
    await _tap(tester, 'clip-group-part-row-part-0');
    await _tap(tester, 'clip-group-time-part-0');
    await _tap(tester, 'clip-group-part-sheet-done');
    final shown = [
      for (var index = 0; index < 3; index++) _rowTime(tester, 'part-$index')
    ];
    expect(shown, [
      _thaiTime(DateTime(2026, 11, 12, 20, 45)),
      _thaiTime(DateTime(2026, 11, 12, 21, 30)),
      _thaiTime(DateTime(2026, 11, 13, 0, 30)),
    ]);
    expect(harness.controller.canSubmit, isTrue);
    expect(harness.controller.confirmLabel, 'ยืนยันตั้งเวลา 3 ตอน');
    await harness.controller.submit();
    await tester.pumpAndSettle();
    final submitted = harness.submitted!;
    expect(submitted.deliveryMode, ClipGroupDeliveryMode.scheduled);
    expect([for (final item in submitted.items) _thaiTime(item.scheduledAt!)],
        shown);
    expect(tester.takeException(), isNull);
  });

  for (final (code, title, spacing, missing) in [
    ('en', 'Schedule the whole set', 'Every day', 'No time chosen yet'),
    ('vi', 'Lên lịch cả bộ', 'Mỗi ngày', 'Chưa chọn giờ'),
    ('tl', 'I-iskedyul ang buong set', 'Araw-araw', 'Wala pang napiling oras'),
  ]) {
    testWidgets('rows and the whole-set helper are translated ($code)',
        (tester) async {
      final (channels, captionLabel, preview, confirm) =
          _translatedReview[code]!;
      final harness = await _mount(tester, locale: Locale(code));
      expect(_rowTime(tester, 'part-0'), missing);
      expect(find.text(title), findsOneWidget);
      expect(find.text('ตั้งเวลาทั้งชุด'), findsNothing);
      await _tap(tester, 'clip-group-set-time');
      expect(
          find.descendant(
              of: _key('clip-group-set-time-sheet'),
              matching: find.text(title)),
          findsOneWidget);
      expect(find.text(spacing), findsOneWidget);
      expect(find.textContaining('ตอน'), findsNothing);
      expect(find.textContaining('ทุก'), findsNothing);
      await _tap(tester, 'clip-group-set-time-close');
      expect(find.text(channels), findsOneWidget);
      // The sample caption is the word "Caption" too.
      expect(
          find.descendant(
              of: _key('clip-group-part-part-0'),
              matching: find.text(captionLabel)),
          findsWidgets);
      expect(find.text(preview), findsNWidgets(3));
      expect(find.textContaining('ช่องทาง'), findsNothing);
      expect(find.textContaining('แคปชั่น'), findsNothing);
      expect(find.textContaining('พรีวิว'), findsNothing);
      expect(harness.controller.confirmLabel, confirm);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('rows and sheets fit a small phone with large text',
      (tester) async {
    await _mount(tester,
        parts: 4,
        accepted: {0},
        size: const Size(320, 640),
        textScale: 1.6,
        scheduled: {1: DateTime(2026, 11, 20, 18, 30)});
    expect(tester.takeException(), isNull);
    await _tap(tester, 'clip-group-part-row-part-1');
    expect(tester.takeException(), isNull);
    await _tap(tester, 'clip-group-part-sheet-close');
    await _tap(tester, 'clip-group-set-time');
    expect(tester.takeException(), isNull);
    await tester.drag(_key('clip-group-set-time-sheet'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
