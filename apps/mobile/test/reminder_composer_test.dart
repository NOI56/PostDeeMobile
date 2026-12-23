import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_kinds.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_reminder_split.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Reminder channels (2026-12-16) in create post: a reminder channel is
// chosen like any channel but has no settings; reminder channels chosen
// with automatic ones go as one post per channel in one send group (the
// server takes them only as separate posts), and a free-plan member's
// reminder channel is never locked. Since 2026-12-17 each reminder kind is
// a channel of its own (INSTAGRAM_PERSONAL, FACEBOOK_PROFILE,
// FACEBOOK_GROUP), with its own row beside the brand's automatic one.

final _rev = 'a' * 64;

SocialConnectionResult _automatic(String platform, String id,
        {bool planLocked = false}) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: _rev,
      displayName: '@$id',
      externalAccountId: 'ext-$id',
      planLocked: planLocked,
    );

SocialConnectionResult _reminder(ReminderAccountKind kind, String id) =>
    SocialConnectionResult(
      platform: kind.platform,
      connected: true,
      connectionId: id,
      connectionRevision: _rev,
      displayName: 'ร้านของฉัน',
      deliveryMode: reminderDeliveryMode,
      accountKind: kind,
    );

const _personal = ReminderAccountKind.personal;

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
      platform: account.platform,
      state: SocialPublishingState.connected,
      connectionId: account.connectionId,
      connectionRevision: account.connectionRevision,
    );

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.connections) : super(locale: const Locale('th')) {
    initialVideo = makeVideo('reminder.mp4');
  }

  List<SocialConnectionResult> connections;
  final posts = <CreatePostRequest>[];
  var postNumber = 0;
  Object? postError;

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialVideoPath: initialVideo!.path,
      initialVideoName: initialVideo!.name,
      initialVideoSizeBytes: initialVideo!.sizeBytes,
      initialVideoWidth: initialVideo!.width,
      initialVideoHeight: initialVideo!.height,
      initialVideoDurationSeconds: initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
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
            for (final account in connections)
              if (account.connected) _ready(account),
          ],
      checkPublishingReadiness: () async {},
      openPaywall: (_) async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/reminder/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        posts.add(request);
        if (postError case final error?) throw error;
        postNumber++;
        return QueuedPostResult(
            id: 'post-$postNumber',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      });
}

Finder _key(String key) => find.byKey(ValueKey(key));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openChannels(WidgetTester tester, _Fixture fixture) async {
  addTearDown(fixture.dispose);
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
  await goToUploaderStep(tester, 1);
  await tester.enterText(_key('uploader-caption-field'), 'caption');
  await goToUploaderStep(tester, 2);
  await tester.pumpAndSettle();
}

const _basicQuota = SubscriptionStatusResult(
    userId: videoEnglishOwner,
    plan: 'BASIC',
    status: 'ACTIVE',
    monthlyPostLimit: 5,
    usedPostsThisMonth: 0,
    remainingPostsThisMonth: 5,
    canSchedule: false,
    canUseAiCaptions: true,
    canUseAnalytics: false);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets(
      'a free-plan reminder channel is selectable, has no settings and '
      'is never locked', (tester) async {
    final fixture = _Fixture([
      _automatic('YOUTUBE_SHORTS', 'yt1'),
      _reminder(_personal, 'rem-ig'),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false, planLocked: true),
    ])..quota = _basicQuota;
    await _openChannels(tester, fixture);

    expect(_key('uploader-platform-row-INSTAGRAM_PERSONAL'), findsOneWidget);
    expect(
        _key('uploader-platform-locked-row-INSTAGRAM_PERSONAL'), findsNothing);
    // The automatic Instagram channel is not connected, so it has no row.
    expect(_key('uploader-platform-row-INSTAGRAM_REELS'), findsNothing);
    // Facebook stays locked for automatic posting.
    expect(_key('uploader-platform-locked-row-FACEBOOK_REELS'), findsOneWidget);
    expect(_text('แจ้งเตือนให้โพสต์เอง'), findsOneWidget);
    expect(_text('Instagram ส่วนตัว'), findsOneWidget);
    expect(
        _key('uploader-platform-note-INSTAGRAM_PERSONAL'), findsOneWidget);

    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    expect(
        _key('uploader-platform-settings-INSTAGRAM_PERSONAL'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a reminder channel still named after its kind shows the name once',
      (tester) async {
    final fixture = _Fixture([
      _automatic('YOUTUBE_SHORTS', 'yt1'),
      SocialConnectionResult(
        platform: ReminderAccountKind.personal.platform,
        connected: true,
        connectionId: 'rem-ig',
        connectionRevision: _rev,
        displayName: 'Instagram ส่วนตัว',
        deliveryMode: reminderDeliveryMode,
        accountKind: ReminderAccountKind.personal,
      ),
      _reminder(ReminderAccountKind.group, 'rem-fb-group'),
    ]);
    await _openChannels(tester, fixture);

    // The default name repeats the row title, so the account line is gone.
    expect(_key('uploader-platform-account-INSTAGRAM_PERSONAL'), findsNothing);
    expect(_text('Instagram ส่วนตัว'), findsOneWidget);
    // A name of the member's own still shows.
    expect(tester.widget<Text>(_key('uploader-platform-account-FACEBOOK_GROUP')).data,
        'ร้านของฉัน');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the channel count counts brands out of the listed channels, as Home '
      'does (2026-12-18)', (tester) async {
    // Home said "เชื่อมต่อแล้ว 2/5" while create post said "เชื่อมต่อแล้ว 3"
    // because it counted the Instagram personal account on its own.
    final fixture = _Fixture([
      _automatic('TIKTOK', 'tt1'),
      _automatic('INSTAGRAM_REELS', 'ig1'),
      _reminder(_personal, 'rem-ig'),
      const SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
      const SocialConnectionResult(platform: 'THREADS', connected: false),
    ]);
    await _openChannels(tester, fixture);

    expect(_key('uploader-platform-row-INSTAGRAM_PERSONAL'), findsOneWidget);
    expect(_text('เชื่อมต่อแล้ว 2/5 ช่องทาง'), findsOneWidget);
    expect(_text('เชื่อมต่อแล้ว 3 ช่องทาง'), findsNothing);
  });

  testWidgets(
      'a reminder channel alone counts for its brand in the channel count',
      (tester) async {
    final fixture = _Fixture([
      _automatic('YOUTUBE_SHORTS', 'yt1'),
      _reminder(_personal, 'rem-ig'),
      const SocialConnectionResult(platform: 'TIKTOK', connected: false),
      const SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ]);
    await _openChannels(tester, fixture);

    // Threads is not listed by this server, so the count is out of four.
    expect(_text('เชื่อมต่อแล้ว 2/4 ช่องทาง'), findsOneWidget);
  });

  testWidgets('reminder channels with automatic ones go as separate posts',
      (tester) async {
    final fixture = _Fixture([
      _reminder(_personal, 'rem-ig'),
      _automatic('FACEBOOK_REELS', 'fb1'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_REELS'));
    await answerChannelSettingsSheets(tester);

    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts, hasLength(2));
    final requestIds = fixture.posts.map((post) => post.clientRequestId);
    final base = requestIds.first.split(':').first;
    expect(requestIds.toSet(), {
      separateScheduleRequestId(base, SocialPlatform.instagramPersonal),
      separateScheduleRequestId(base, SocialPlatform.facebookReels),
    });
    for (final post in fixture.posts) {
      expect(post.platforms, hasLength(1));
      expect(post.sendGroupId, separateSendGroupId(base));
      // Every part keeps the post's one shared time (post now here).
      expect(post.scheduledAt, isNull);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an Instagram professional account and a personal one are two rows '
      'and go as two posts', (tester) async {
    final fixture = _Fixture([
      _automatic('INSTAGRAM_REELS', 'ig1'),
      _reminder(_personal, 'rem-ig'),
    ]);
    await _openChannels(tester, fixture);
    expect(_key('uploader-platform-row-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('uploader-platform-row-INSTAGRAM_PERSONAL'), findsOneWidget);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_REELS'));
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await answerChannelSettingsSheets(tester);

    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts, hasLength(2));
    final byPlatform = {
      for (final post in fixture.posts) post.platforms.single: post,
    };
    expect(byPlatform.keys.toSet(), {'INSTAGRAM_REELS', 'INSTAGRAM_PERSONAL'});
    final base =
        fixture.posts.first.clientRequestId.split(':').first;
    expect(fixture.posts.map((post) => post.sendGroupId).toSet(),
        {separateSendGroupId(base)});
    // Each post carries only its own channel's settings.
    expect(byPlatform['INSTAGRAM_PERSONAL']!.platformSettings.keys,
        everyElement('INSTAGRAM_PERSONAL'));
    expect(byPlatform['INSTAGRAM_REELS']!.platformSettings.keys,
        everyElement('INSTAGRAM_REELS'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Facebook profile and a Facebook group go as one post',
      (tester) async {
    final fixture = _Fixture([
      _reminder(ReminderAccountKind.profile, 'rem-fbp'),
      _reminder(ReminderAccountKind.group, 'rem-fbg'),
    ]);
    await _openChannels(tester, fixture);
    expect(_text('โปรไฟล์ Facebook'), findsOneWidget);
    expect(_text('กลุ่ม Facebook'), findsOneWidget);
    await _tap(tester, _key('uploader-platform-FACEBOOK_PROFILE'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_GROUP'));

    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts, hasLength(1));
    expect(fixture.posts.single.platforms,
        ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
    expect(fixture.posts.single.clientRequestId, isNot(contains(':')));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'review shows how a reminder channel works instead of its settings',
      (tester) async {
    final fixture = _Fixture([
      _reminder(_personal, 'rem-ig'),
      _automatic('YOUTUBE_SHORTS', 'yt1'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 3);

    expect(
        find.descendant(
            of: _key('publish-review-outcome-INSTAGRAM_PERSONAL'),
            matching: _text(
                'PostDee จะเตือนเมื่อถึงเวลา แล้วคุณกดโพสต์ในแอป Instagram เอง')),
        findsOneWidget);
    expect(_text('Reels + ฟีด'), findsNothing);
    expect(find.textContaining('สร้างโดย AI'), findsNothing);
    expect(find.textContaining('ตั้งเป็นส่วนตัวรายโพสต์ไม่ได้'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the clip step says reminder channels use no credit on Pro, and the '
      'cost returns with an automatic channel', (tester) async {
    final fixture = _Fixture([
      _reminder(_personal, 'rem-ig'),
      _automatic('YOUTUBE_SHORTS', 'yt1'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 0);
    expect(_key('uploader-post-quota-reminder-free'), findsOneWidget);
    expect(_text('· ช่องทางแจ้งเตือนไม่ใช้เครดิต'), findsOneWidget);
    expect(_key('uploader-post-quota-unit-hint'), findsNothing);

    await goToUploaderStep(tester, 2);
    await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));
    await answerChannelSettingsSheets(tester);
    await goToUploaderStep(tester, 0);
    expect(_key('uploader-post-quota-unit-hint'), findsOneWidget);
    expect(_key('uploader-post-quota-reminder-free'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a free-plan reminder post still costs a credit per channel',
      (tester) async {
    final fixture = _Fixture([_reminder(_personal, 'rem-ig')])
      ..quota = _basicQuota;
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 0);
    expect(_key('uploader-post-quota-unit-hint'), findsOneWidget);
    expect(_key('uploader-post-quota-reminder-free'), findsNothing);
  });

  testWidgets('reminder channels alone stay one post', (tester) async {
    final fixture = _Fixture([
      _reminder(_personal, 'rem-ig'),
      _reminder(ReminderAccountKind.group, 'rem-fb'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_GROUP'));
    await answerChannelSettingsSheets(tester);

    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts, hasLength(1));
    expect(fixture.posts.single.platforms,
        unorderedEquals(['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP']));
    expect(fixture.posts.single.clientRequestId, isNot(contains(':')));
  });

  testWidgets(
      'a server refusal for mixing explains that reminder channels go '
      'separately', (tester) async {
    final fixture = _Fixture([
      _reminder(_personal, 'rem-ig'),
    ])
      ..postError = const ApiException('separate',
          statusCode: 409, code: 'REMINDER_CHANNEL_SEPARATE_POST');
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 3);
    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts, hasLength(1));
    final drawn = [
      for (final widget in tester.widgetList<RichText>(find.byType(RichText)))
        widget.text.toPlainText().replaceAll(postDeeWordJoiner, ''),
    ];
    expect(drawn, contains(reminderMixedSendMessage), reason: '$drawn');
    expect(tester.takeException(), isNull);
  });

  group('plan', () {
    test('a reminder split survives a draft save and stays off the switch',
        () {
      const plan = PlatformSchedulePlan(
          times: {SocialPlatform.tiktok: null}, splitForReminder: true);
      final json = plan.toJson();
      expect(json['reminderSplit'], isTrue);
      expect(json.containsKey('trimSplit'), isFalse);
      final read = PlatformSchedulePlan.fromJson(json)!;
      expect(read.splitForReminder, isTrue);
      expect(read, plan);
      expect(read.withAccepted(SocialPlatform.tiktok, 'p').splitForReminder,
          isTrue);
      // Older drafts read as no reminder split.
      expect(
          PlatformSchedulePlan.fromJson(const {'times': {}})!.splitForReminder,
          isFalse);
    });
  });

  group('website composer', () {
    bool reminder(SocialPlatform platform) => platform.isReminder;

    test('a mixed choice becomes two posts in one send group', () {
      final groups = webComposerPostGroups(
          requestId: 'web-1',
          platforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.instagramReels,
            SocialPlatform.instagramPersonal,
            SocialPlatform.facebookReels,
            SocialPlatform.facebookProfile,
            SocialPlatform.facebookGroup,
          ],
          isReminder: reminder);
      expect(groups, hasLength(2));
      expect(groups[0].requestId, 'web-1:automatic');
      expect(groups[0].platforms, [
        SocialPlatform.tiktok,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      ]);
      expect(groups[1].requestId, 'web-1:reminder');
      // A profile and a group go together in the one reminder post.
      expect(groups[1].platforms, [
        SocialPlatform.instagramPersonal,
        SocialPlatform.facebookProfile,
        SocialPlatform.facebookGroup,
      ]);
    });

    // Full check 2026-12-23: with the plain id a retry after the other kind
    // was ticked used another id, and the first post went out twice.
    test('one kind of channel is one post, under the id it keeps in a mix',
        () {
      expect(
          webComposerPostGroups(
              requestId: 'web-1',
              platforms: const [SocialPlatform.tiktok],
              isReminder: reminder),
          [
            (
              requestId: 'web-1:automatic',
              platforms: const [SocialPlatform.tiktok]
            )
          ]);
      expect(
          webComposerPostGroups(
                  requestId: 'web-1',
                  platforms: const [
                    SocialPlatform.facebookProfile,
                    SocialPlatform.facebookGroup,
                  ],
                  isReminder: reminder)
              .single
              .requestId,
          'web-1:reminder');
    });
  });
}
