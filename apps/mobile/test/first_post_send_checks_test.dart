import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// A shorter first post (Codex review 2026-12-18, owner "เริ่มทำเลย"
// 2026-12-21):
// - Review names the post credits a single post uses next to its confirm
//   button, counted like the send (one per channel, reminder channels free
//   on Pro and Business), and says when they are not enough.
// - A free member whose phone is not verified is asked to verify at the
//   moment it matters (sending, or the AI button) in a card with "Verify
//   phone number" and "Not now"; the post stays as it was and the seller
//   sends again themself.

final _rev = 'a' * 64;

SocialConnectionResult _automatic(String platform, String id) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: _rev,
      displayName: '@$id',
      externalAccountId: 'ext-$id',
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

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
      platform: account.platform,
      state: SocialPublishingState.connected,
      connectionId: account.connectionId,
      connectionRevision: account.connectionRevision,
    );

final _channels = [
  _automatic('INSTAGRAM_REELS', 'ig1'),
  _automatic('YOUTUBE_SHORTS', 'yt1'),
];

SubscriptionStatusResult _paid(String plan, {required int left}) =>
    SubscriptionStatusResult(
        userId: videoEnglishOwner,
        plan: plan,
        status: 'ACTIVE',
        monthlyPostLimit: 120,
        usedPostsThisMonth: 120 - left,
        remainingPostsThisMonth: left,
        canSchedule: true,
        canUseAiCaptions: true,
        canUseAnalytics: false);

const _business = SubscriptionStatusResult(
    userId: videoEnglishOwner,
    plan: 'BUSINESS',
    status: 'ACTIVE',
    unlimitedPosts: true,
    canSchedule: true,
    canUseAiCaptions: true,
    canUseAnalytics: false);

/// A new free member: nothing claimed until the phone is verified.
const _basicPhoneGate = SubscriptionStatusResult(
    userId: videoEnglishOwner,
    plan: 'BASIC',
    status: 'ACTIVE',
    monthlyPostLimit: 0,
    usedPostsThisMonth: 0,
    remainingPostsThisMonth: 0,
    availablePostUnits: 0,
    canSchedule: false,
    canUseAiCaptions: false,
    canUseAnalytics: false,
    requiresPhoneVerification: true,
    freeWelcome: FreeWelcome(
        postUnits: 4, aiCaptions: 6, days: 21,
        status: FreeWelcomeStatus.phoneRequired));

/// The same member once the phone is verified.
final _basicWelcome = SubscriptionStatusResult(
    userId: videoEnglishOwner,
    plan: 'BASIC',
    status: 'ACTIVE',
    monthlyPostLimit: 0,
    usedPostsThisMonth: 0,
    remainingPostsThisMonth: 0,
    availablePostUnits: 4,
    canSchedule: false,
    canUseAiCaptions: true,
    canUseAnalytics: false,
    phoneVerified: true,
    freeWelcome: FreeWelcome(
        postUnits: 4,
        aiCaptions: 6,
        days: 21,
        status: FreeWelcomeStatus.active,
        expiresAt: DateTime.utc(2027, 1, 11),
        remainingPostUnits: 4,
        remainingAiCaptions: 6));

const _basicCaptionsPhoneGate = CaptionQuotaResult(
    plan: 'BASIC',
    quota: RealClipCaptionQuota(
        limit: 0, usedThisMonth: 0, remainingThisMonth: 0),
    freeWelcome: FreeWelcome(
        postUnits: 4, aiCaptions: 6, days: 21,
        status: FreeWelcomeStatus.phoneRequired));

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.connections,
      {super.locale = const Locale('th'), this.withVerifyPhone = true}) {
    initialVideo = makeVideo('first-post.mp4');
  }

  final List<SocialConnectionResult> connections;
  final bool withVerifyPhone;
  CaptionQuotaResult captionQuota = const CaptionQuotaResult(
      plan: 'PRO',
      quota: RealClipCaptionQuota(
          limit: 120, usedThisMonth: 0, remainingThisMonth: 120));

  /// What the send's own plan check reads, when it differs from the saved
  /// count (a phone that needs verifying after all).
  SubscriptionStatusResult? sendQuota;

  /// The plan once the phone screen has verified the number.
  SubscriptionStatusResult? afterVerify;
  final posts = <CreatePostRequest>[];
  int phoneVerifications = 0;
  int paywallOpens = 0;
  int generations = 0;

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
      loadSubscription: () async => sendQuota ?? quota,
      loadPostQuota: () async {
        quotaReads++;
        return quota;
      },
      loadCaptionQuota: () async {
        captionQuotaReads++;
        return captionQuota;
      },
      loadSocialConnections: () async {
        connectionReads++;
        return connections;
      },
      loadSocialPublishingReadiness: () async => [
            for (final account in connections)
              if (account.connected) _ready(account),
          ],
      checkPublishingReadiness: () async {},
      verifyPhone: withVerifyPhone
          ? (_) async {
              phoneVerifications++;
              if (afterVerify case final verified?) {
                quota = verified;
                sendQuota = null;
              }
            }
          : null,
      openPaywall: (_) async => paywallOpens++,
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/first-post/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
      generateRealClipCaption: (_) async {
        generations++;
        throw StateError('These checks must not spend AI credits');
      },
      createPost: (request) async {
        posts.add(request);
        return QueuedPostResult(
            id: 'post-${posts.length}',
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

Finder _containing(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(value),
    description: 'text containing "$value"');

Finder _summary(String value) =>
    find.descendant(of: _key('uploader-sticky-summary'), matching: _text(value));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _mount(WidgetTester tester, _Fixture fixture) async {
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
}

/// Writes a caption, picks [channels] and opens review.
Future<void> _toReview(
    WidgetTester tester, _Fixture fixture, List<String> channels) async {
  await _mount(tester, fixture);
  await goToUploaderStep(tester, 1);
  await tester.enterText(_key('uploader-caption-field'), 'caption');
  await goToUploaderStep(tester, 2);
  await tester.pumpAndSettle();
  for (final channel in channels) {
    await _tap(tester, _key('uploader-platform-$channel'));
  }
  await answerChannelSettingsSheets(tester);
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
}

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

  group('review names the post credits a send uses', () {
    testWidgets('one credit per channel, out of what the seller has',
        (tester) async {
      final fixture = _Fixture(_channels)..quota = _paid('STARTER', left: 5);
      await _toReview(
          tester, fixture, const ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS']);
      expect(_summary('ครั้งนี้ใช้ 2 จาก 5 เครดิตโพสต์'), findsOneWidget);
      expect(_summary('ส่ง 2 ช่องทาง'), findsNothing);

      // Fewer channels, fewer credits; opening review spends nothing.
      await goToUploaderStep(tester, 2);
      await _tap(tester, _key('uploader-platform-YOUTUBE_SHORTS'));
      await goToUploaderStep(tester, 3);
      await tester.pumpAndSettle();
      expect(_summary('ครั้งนี้ใช้ 1 จาก 5 เครดิตโพสต์'), findsOneWidget);
      expect(fixture.posts, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('credits that cannot cover the send say so before confirming',
        (tester) async {
      final fixture = _Fixture(_channels)..quota = _paid('STARTER', left: 1);
      await _toReview(
          tester, fixture, const ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS']);
      final line = _summary('เครดิตโพสต์ไม่พอ ครั้งนี้ใช้ 2 มี 1');
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).style?.color, AppTheme.warning);

      // The confirm still leads to the plans card, as before.
      await _tap(tester, _key('publish-review-confirm'));
      expect(_key('uploader-plans-sheet-open'), findsOneWidget);
      expect(fixture.posts, isEmpty);
    });

    testWidgets('a reminder channel on Pro uses no credit', (tester) async {
      final fixture = _Fixture([
        _reminder(ReminderAccountKind.personal, 'rem-ig'),
        _automatic('YOUTUBE_SHORTS', 'yt1'),
      ])
        ..quota = _paid('PRO', left: 40);
      await _toReview(
          tester, fixture, const ['INSTAGRAM_PERSONAL', 'YOUTUBE_SHORTS']);
      expect(_summary('ครั้งนี้ใช้ 1 จาก 40 เครดิตโพสต์'), findsOneWidget);
    });

    testWidgets(
        'a send the line says fits is not refused for its reminder channel',
        (tester) async {
      final fixture = _Fixture([
        _reminder(ReminderAccountKind.personal, 'rem-ig'),
        _automatic('YOUTUBE_SHORTS', 'yt1'),
      ])
        ..quota = _paid('PRO', left: 1);
      await _toReview(
          tester, fixture, const ['INSTAGRAM_PERSONAL', 'YOUTUBE_SHORTS']);
      expect(_summary('ครั้งนี้ใช้ 1 จาก 1 เครดิตโพสต์'), findsOneWidget);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      expect(_key('uploader-plans-sheet-open'), findsNothing);
      expect(fixture.posts.expand((post) => post.platforms),
          unorderedEquals(['INSTAGRAM_PERSONAL', 'YOUTUBE_SHORTS']));
    });

    testWidgets('reminder channels alone on Pro keep the plain summary',
        (tester) async {
      final fixture = _Fixture([
        _reminder(ReminderAccountKind.personal, 'rem-ig'),
      ])
        ..quota = _paid('PRO', left: 40);
      await _toReview(tester, fixture, const ['INSTAGRAM_PERSONAL']);
      expect(_summary('ส่ง 1 ช่องทาง'), findsOneWidget);
    });

    testWidgets('Business has no count to show', (tester) async {
      final fixture = _Fixture(_channels)..quota = _business;
      await _toReview(
          tester, fixture, const ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS']);
      expect(_summary('ส่ง 2 ช่องทาง'), findsOneWidget);
      expect(find.textContaining('เครดิตโพสต์'), findsNothing);
    });

    testWidgets('a phone still to verify shows no numbers', (tester) async {
      final fixture = _Fixture(_channels)..quota = _basicPhoneGate;
      await _toReview(tester, fixture, const ['YOUTUBE_SHORTS']);
      expect(_summary('ส่ง 1 ช่องทาง'), findsOneWidget);
      expect(find.textContaining('ครั้งนี้ใช้'), findsNothing);
    });

    for (final (left, expected) in const [
      (5, 'This send uses 2 of your 5 post credits'),
      (1, 'Not enough post credits: this send needs 2 and you have 1'),
    ]) {
      testWidgets('the line is translated: $expected', (tester) async {
        final fixture = _Fixture(_channels, locale: const Locale('en'))
          ..quota = _paid('STARTER', left: left);
        await _toReview(
            tester, fixture, const ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS']);
        expect(_summary(expected), findsOneWidget);
      });
    }

    testWidgets('the last credit reads naturally in English', (tester) async {
      final fixture = _Fixture(_channels, locale: const Locale('en'))
        ..quota = _paid('STARTER', left: 1);
      await _toReview(tester, fixture, const ['INSTAGRAM_REELS']);
      expect(_summary('This send uses your last post credit'), findsOneWidget);
    });
  });

  group('a free member verifies the phone when it matters', () {
    testWidgets(
        'sending asks to verify, keeps the post, and the seller sends again',
        (tester) async {
      final fixture = _Fixture(_channels)
        ..quota = _basicPhoneGate
        ..afterVerify = _basicWelcome;
      await _toReview(tester, fixture, const ['YOUTUBE_SHORTS']);
      final readsBefore = fixture.quotaReads;

      await _tap(tester, _key('publish-review-confirm'));
      expect(_key('uploader-verify-phone-sheet'), findsOneWidget);
      expect(_text('รับเครดิตฟรี'), findsOneWidget);
      // The offer's numbers come from the server.
      expect(
          _containing('ยืนยันเบอร์โทรเพื่อรับ 4 เครดิตโพสต์และ '
              '6 เครดิตแคปชั่น AI ฟรี ใช้ได้ 21 วัน'),
          findsOneWidget);
      expect(_containing('สิ่งที่เตรียมไว้ยังอยู่ครบ'), findsOneWidget);
      expect(fixture.posts, isEmpty);

      await _tap(tester, _key('uploader-verify-phone-sheet-verify'));
      expect(fixture.phoneVerifications, 1);
      expect(_key('uploader-verify-phone-sheet'), findsNothing);
      // Back on review with everything kept, and the credits read again.
      expect(_key('uploader-step-review'), findsOneWidget);
      expect(fixture.quotaReads, greaterThan(readsBefore));
      expect(fixture.captionQuotaReads, greaterThan(1));
      expect(_summary('ครั้งนี้ใช้ 1 จาก 4 เครดิตโพสต์'), findsOneWidget);
      expect(fixture.posts, isEmpty);

      // The seller sends it themself.
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      expect(fixture.posts, hasLength(1));
      expect(fixture.posts.single.caption, 'caption');
      expect(fixture.posts.single.platforms, ['YOUTUBE_SHORTS']);
    });

    testWidgets('"Not now" leaves the post as it was', (tester) async {
      final fixture = _Fixture(_channels)..quota = _basicPhoneGate;
      await _toReview(tester, fixture, const ['YOUTUBE_SHORTS']);
      await _tap(tester, _key('publish-review-confirm'));
      await _tap(tester, _key('uploader-verify-phone-sheet-later'));
      expect(_key('uploader-verify-phone-sheet'), findsNothing);
      expect(fixture.phoneVerifications, 0);
      expect(fixture.posts, isEmpty);
      expect(_key('uploader-step-review'), findsOneWidget);
      expect(fixture.paywallOpens, 0);
    });

    testWidgets('a phone the send finds unverified asks once the send stops',
        (tester) async {
      // The saved count said nothing; the send's own check says verify.
      final fixture = _Fixture(_channels)
        ..quota = _paid('STARTER', left: 5)
        ..sendQuota = _basicPhoneGate;
      await _toReview(tester, fixture, const ['YOUTUBE_SHORTS']);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      expect(_key('uploader-verify-phone-sheet'), findsOneWidget);
      await _tap(tester, _key('uploader-verify-phone-sheet-verify'));
      expect(fixture.phoneVerifications, 1);
      expect(fixture.posts, isEmpty);
    });

    testWidgets('without a phone flow the send keeps its message',
        (tester) async {
      final fixture = _Fixture(_channels, withVerifyPhone: false)
        ..quota = _basicPhoneGate;
      await _toReview(tester, fixture, const ['YOUTUBE_SHORTS']);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      expect(_key('uploader-verify-phone-sheet'), findsNothing);
      expect(find.textContaining('ยืนยันเบอร์โทรก่อน จึงจะใช้เครดิตฟรีได้'),
          findsWidgets);
      expect(fixture.posts, isEmpty);
    });

    testWidgets('the AI button offers the phone instead of the plans',
        (tester) async {
      final fixture = _Fixture(_channels)
        ..quota = _basicPhoneGate
        ..captionQuota = _basicCaptionsPhoneGate;
      await _mount(tester, fixture);
      await goToUploaderStep(tester, 1);
      final action = _key('uploader-ai-generate-button');
      await tester.scrollUntilVisible(action, 160,
          scrollable: uploaderMainScroll);
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: action, matching: _text('ยืนยันเบอร์เพื่อใช้ AI ฟรี')),
          findsOneWidget);
      final captionReads = fixture.captionQuotaReads;

      await _tap(tester, action);
      expect(_key('uploader-verify-phone-sheet'), findsOneWidget);
      await _tap(tester, _key('uploader-verify-phone-sheet-verify'));
      expect(fixture.phoneVerifications, 1);
      expect(fixture.captionQuotaReads, greaterThan(captionReads));
      expect(fixture.paywallOpens, 0);
      expect(fixture.generations, 0);
    });

    testWidgets('the sheet is translated', (tester) async {
      final fixture = _Fixture(_channels, locale: const Locale('en'))
        ..quota = _basicPhoneGate;
      await _toReview(tester, fixture, const ['YOUTUBE_SHORTS']);
      await _tap(tester, _key('publish-review-confirm'));
      expect(_text('Get your free credits'), findsOneWidget);
      expect(
          _containing('Verify your phone to get 4 free post credits '
              'and 6 free AI caption credits for 21 days'),
          findsOneWidget);
      expect(_containing('Everything you prepared stays here.'),
          findsOneWidget);
      expect(_text('Verify phone number'), findsOneWidget);
      expect(_text('Not now'), findsOneWidget);
    });

    for (final (code, title, subtitle) in const [
      (
        'th',
        'ก่อนส่งโพสต์',
        'แพ็กเกจ Basic ต้องยืนยันก่อนส่ง เตรียมโพสต์ไว้ก่อนได้'
      ),
      (
        'en',
        'Before you can post',
        'Basic needs this before sending. You can prepare your post first.'
      ),
    ]) {
      testWidgets('the first step says the post can be prepared first: $code',
          (tester) async {
        final fixture = _Fixture(_channels, locale: Locale(code))
          ..quota = _basicPhoneGate;
        await _mount(tester, fixture);
        final box = _key('uploader-posting-checklist');
        expect(box, findsOneWidget);
        expect(find.descendant(of: box, matching: _text(title)),
            findsOneWidget);
        expect(find.descendant(of: box, matching: _text(subtitle)),
            findsOneWidget);
      });
    }
  });
}
