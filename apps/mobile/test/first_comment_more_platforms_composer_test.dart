import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/first_comment_targets.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/reminder_post_texts_card.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_tiktok_video_preparer.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Automatic first comment on TikTok, YouTube Shorts and Threads (round 3,
// 2026-12-17) in the caption step's card, review and the phone's send: the
// field's limit is the smallest of the channels that take the comment
// (TikTok 150, Threads 500), a comment written before a shorter limit stays
// and says it is too long, and the send waits until it fits.

final _rev = 'a' * 64;

const _tikTokTooLong =
    'A first comment for TikTok can be at most 150 characters.';
const _threadsTooLong =
    'A first comment for Threads can be at most 500 characters.';
const _threadsTooLongThai =
    'คอมเมนต์แรกสำหรับ Threads ยาวได้ไม่เกิน 500 ตัวอักษร';
const _tikTokNote =
    'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.';
const _tikTokNoteThai =
    'บน TikTok คอมเมนต์จะขึ้นหลัง TikTok ตรวจคลิปเสร็จ อาจใช้เวลาหลายนาทีถึงหลายชั่วโมง';

SocialConnectionResult _automatic(String platform, String id,
        {bool firstCommentEnabled = true, bool directPost = false}) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: _rev,
      displayName: '@$id',
      externalAccountId: 'ext-$id',
      firstCommentEnabled: firstCommentEnabled,
      directPostEnabled: directPost,
      directPostPublicOnly: directPost,
    );

/// A TikTok account that may post publicly and allows comments.
TikTokPublishingOptionsResult _tikTokOptions(String connectionId) =>
    TikTokPublishingOptionsResult(
      connectionId: connectionId,
      creatorInfoRevision: _rev,
      creatorInfo: const TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: 'shop',
        creatorNickname: 'Shop',
        privacyLevelOptions: [TikTokPrivacyLevel.publicToEveryone],
        commentDisabled: false,
        duetDisabled: false,
        stitchDisabled: false,
        maxVideoPostDurationSec: 600,
      ),
    );

SocialPublishingConnectionReadiness _ready(SocialConnectionResult account) =>
    SocialPublishingConnectionReadiness(
      platform: account.platform,
      state: SocialPublishingState.connected,
      connectionId: account.connectionId,
      connectionRevision: account.connectionRevision,
    );

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.connections) : super(locale: const Locale('th')) {
    initialVideo = makeVideo('first-comment-more.mp4');
  }

  final List<SocialConnectionResult> connections;
  final posts = <CreatePostRequest>[];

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
      prepareTikTokVideo: testPrepareTikTokVideo,
      loadTikTokPublishingOptions: () async => _tikTokOptions('tt1'),
      loadTikTokDurationOptions: () async => _tikTokOptions('tt1'),
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async => connections,
      loadSocialPublishingReadiness: () async => [
            for (final account in connections)
              if (account.connected) _ready(account),
          ],
      checkPublishingReadiness: () async {},
      openPaywall: (_) async {},
      createUpload: (_) async => const UploadResult(
          id: 'upload',
          videoS3Key: 'uploads/first-comment-more/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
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
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

String _textOf(Widget widget) => widget is Text
    ? _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
    : '';

Finder _text(String value) => find.byWidgetPredicate(
    (widget) => widget is Text && _textOf(widget) == value,
    description: 'text "$value"');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = _key(key);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(_key(key)).controller!.text;

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _englishApp(Widget child) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: PostDeeLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)));

/// Settings TikTok posts directly with, comments allowed unless [comments]
/// is false.
PlatformPublishSettings _direct(
        {bool comments = true, bool kids = false, String comment = 'Hi'}) =>
    PlatformPublishSettings(
      tiktokPublishMode: TikTokPublishMode.directPost,
      tiktokPrivacyLevel: TikTokPrivacyLevel.publicToEveryone,
      tiktokCreatorInfoRevision: _rev,
      tiktokAllowComment: comments,
      tiktokMusicUsageConfirmed: true,
      youtubeTitle: 'Title',
      youtubeMadeForKids: kids,
      youtubeContainsSyntheticMedia: false,
      firstComment: comment,
    );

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

  group('card', () {
    Future<void> pumpCard(WidgetTester tester, Set<SocialPlatform> automatic,
        {String comment = ''}) async {
      _phoneSize(tester);
      var current = comment;
      await tester.pumpWidget(_englishApp(StatefulBuilder(
          builder: (context, setState) => ReminderPostTextsCard(
                firstComment: current,
                note: '',
                targets: FirstCommentTargets.automatic,
                automaticPlatforms: automatic,
                keyPrefix: 'card',
                onFirstCommentChanged: (text) => setState(() => current = text),
                onNoteChanged: (_) {},
              ))));
      await tester.pumpAndSettle();
    }

    testWidgets('TikTok: 150 characters and the timing note', (tester) async {
      await pumpCard(tester, {SocialPlatform.tiktok, SocialPlatform.threads});
      expect(_text('0/150'), findsOneWidget);
      expect(_key('card-first-comment-tiktok'), findsOneWidget);
      expect(_text(_tikTokNote), findsOneWidget);
      expect(_key('card-first-comment-limit'), findsNothing);
      // Typing stops at TikTok's limit.
      await _type(tester, 'card-first-comment', 'x' * 200);
      expect(_fieldText(tester, 'card-first-comment'), 'x' * 150);
      expect(_text('150/150'), findsOneWidget);
      expect(_key('card-first-comment-limit'), findsNothing);
    });

    testWidgets('Threads: 500 characters, no TikTok note', (tester) async {
      await pumpCard(
          tester, {SocialPlatform.threads, SocialPlatform.youtubeShorts});
      expect(_text('0/500'), findsOneWidget);
      expect(_key('card-first-comment-tiktok'), findsNothing);
    });

    testWidgets('YouTube, Instagram and Facebook keep 2,196', (tester) async {
      await pumpCard(tester, {
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      });
      expect(_text('0/2196'), findsOneWidget);
      expect(_key('card-first-comment-tiktok'), findsNothing);
    });

    testWidgets(
        'a comment written before a shorter limit stays, says so and only '
        'gets shorter', (tester) async {
      await pumpCard(tester, {SocialPlatform.tiktok}, comment: 'x' * 200);
      expect(_fieldText(tester, 'card-first-comment'), 'x' * 200);
      expect(_text('200/150'), findsOneWidget);
      expect(_textOf(tester.widget(_key('card-first-comment-limit'))),
          _tikTokTooLong);
      // More typing is refused; deleting is not.
      await _type(tester, 'card-first-comment', 'x' * 260);
      expect(_fieldText(tester, 'card-first-comment'), 'x' * 200);
      await _type(tester, 'card-first-comment', 'x' * 170);
      expect(_fieldText(tester, 'card-first-comment'), 'x' * 170);
      expect(_key('card-first-comment-limit'), findsOneWidget);
      await _type(tester, 'card-first-comment', 'x' * 150);
      expect(_key('card-first-comment-limit'), findsNothing);
      expect(_text('150/150'), findsOneWidget);
    });

    testWidgets('Threads says its own limit', (tester) async {
      await pumpCard(tester, {SocialPlatform.threads}, comment: 'x' * 501);
      expect(_textOf(tester.widget(_key('card-first-comment-limit'))),
          _threadsTooLong);
      expect(_text('501/500'), findsOneWidget);
    });
  });

  group('review list', () {
    Future<void> pumpList(WidgetTester tester, SocialPlatform platform,
        PlatformPublishSettings settings) async {
      _phoneSize(tester);
      await tester.pumpWidget(_englishApp(PublishReviewChannelList(
        platforms: [platform],
        platformSettings: settings,
        connectionDisplayNames: {platform: 'Shop'},
        automaticFirstCommentPlatforms: {platform},
      )));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the comment only where the settings let it go',
        (tester) async {
      await pumpList(tester, SocialPlatform.tiktok, _direct());
      expect(
          tester
              .widget<Text>(_key('publish-review-reminder-first-comment'))
              .data,
          'Hi');
      await pumpList(tester, SocialPlatform.tiktok, _direct(comments: false));
      expect(_key('publish-review-reminder-first-comment'), findsNothing);
      await pumpList(tester, SocialPlatform.tiktok,
          const PlatformPublishSettings(firstComment: 'Hi'));
      expect(_key('publish-review-reminder-first-comment'), findsNothing);

      await pumpList(tester, SocialPlatform.youtubeShorts, _direct());
      expect(_key('publish-review-reminder-first-comment'), findsOneWidget);
      await pumpList(tester, SocialPlatform.youtubeShorts, _direct(kids: true));
      expect(_key('publish-review-reminder-first-comment'), findsNothing);

      await pumpList(tester, SocialPlatform.threads, _direct());
      expect(_key('publish-review-reminder-first-comment'), findsOneWidget);
    });
  });

  group('create post', () {
    Future<void> openChannels(WidgetTester tester, _Fixture fixture) async {
      addTearDown(fixture.dispose);
      _phoneSize(tester);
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

    Future<void> choose(WidgetTester tester, String platform) async {
      await _tap(tester, _key('uploader-platform-$platform'));
      await answerChannelSettingsSheets(tester);
    }

    Map<String, Object?> settingsFor(CreatePostRequest post, String platform) =>
        Map<String, Object?>.from(post.platformSettings[platform] as Map);

    testWidgets(
        'YouTube and Threads take it; a comment longer than Threads takes '
        'waits until it is shortened', (tester) async {
      final fixture = _Fixture([
        _automatic('YOUTUBE_SHORTS', 'yt1'),
        _automatic('THREADS', 'th1'),
      ]);
      await openChannels(tester, fixture);
      await choose(tester, 'YOUTUBE_SHORTS');
      await goToUploaderStep(tester, 1);
      expect(_key('uploader-reminder-post-texts'), findsOneWidget);
      expect(_text('0/2196'), findsOneWidget);
      expect(_key('uploader-reminder-first-comment-tiktok'), findsNothing);
      await _type(tester, 'uploader-reminder-first-comment', 'x' * 600);

      // Threads takes at most 500: the text stays and says so.
      await goToUploaderStep(tester, 2);
      await choose(tester, 'THREADS');
      await goToUploaderStep(tester, 1);
      expect(_fieldText(tester, 'uploader-reminder-first-comment'), 'x' * 600);
      expect(_text('600/500'), findsOneWidget);
      expect(
          _textOf(tester.widget(_key('uploader-reminder-first-comment-limit'))),
          _threadsTooLongThai);

      // Review waits, with the reason on the caption step.
      await tester.tap(_key('uploader-progress-3'));
      await tester.pumpAndSettle();
      expect(_key('uploader-step-caption'), findsOneWidget);
      expect(_key('uploader-step-review'), findsNothing);
      expect(_text(_threadsTooLongThai), findsNWidgets(2));
      expect(fixture.posts, isEmpty);

      // Shortened, the reason goes and the post goes out.
      await _type(tester, 'uploader-reminder-first-comment', 'x' * 450);
      expect(_key('uploader-reminder-first-comment-limit'), findsNothing);
      expect(_text(_threadsTooLongThai), findsNothing);
      await goToUploaderStep(tester, 3);
      expect(
          tester
              .widget<Text>(_key('publish-review-reminder-first-comment'))
              .data,
          'x' * 450);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      final post = fixture.posts.single;
      expect(settingsFor(post, 'YOUTUBE_SHORTS')['firstComment'], 'x' * 450);
      expect(settingsFor(post, 'THREADS')['firstComment'], 'x' * 450);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a TikTok draft never takes it, so its limit and note stay away',
        (tester) async {
      // Without Direct Post on offer, TikTok goes as an inbox draft.
      final fixture = _Fixture([
        _automatic('TIKTOK', 'tt1'),
        _automatic('THREADS', 'th1'),
      ]);
      await openChannels(tester, fixture);
      await choose(tester, 'TIKTOK');
      await choose(tester, 'THREADS');
      await goToUploaderStep(tester, 1);
      expect(_text('0/500'), findsOneWidget);
      expect(_key('uploader-reminder-first-comment-tiktok'), findsNothing);
      expect(_text(_tikTokNoteThai), findsNothing);
      await _type(tester, 'uploader-reminder-first-comment', 'ราคา 199');

      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      final post = fixture.posts.single;
      expect(settingsFor(post, 'TIKTOK')['publishMode'], 'INBOX_DRAFT');
      expect(settingsFor(post, 'TIKTOK').containsKey('firstComment'), isFalse);
      expect(settingsFor(post, 'THREADS')['firstComment'], 'ราคา 199');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a TikTok Direct Post takes it once comments are allowed: 150 '
        'characters, the timing note, and the send', (tester) async {
      final fixture = _Fixture([_automatic('TIKTOK', 'tt1', directPost: true)]);
      await openChannels(tester, fixture);
      await choose(tester, 'TIKTOK');
      // Comments are off until the seller allows them: nothing takes it.
      await goToUploaderStep(tester, 1);
      expect(_key('uploader-reminder-post-texts'), findsNothing);

      await goToUploaderStep(tester, 2);
      await _tap(tester, _key('uploader-platform-settings-TIKTOK'));
      await _tap(tester, _key('uploader-tiktok-allow-comment'));
      await answerChannelSettingsSheets(tester);
      await goToUploaderStep(tester, 1);
      expect(_key('uploader-reminder-post-texts'), findsOneWidget);
      expect(_text('0/150'), findsOneWidget);
      expect(_text(_tikTokNoteThai), findsOneWidget);
      await _type(tester, 'uploader-reminder-first-comment', 'x' * 200);
      expect(_fieldText(tester, 'uploader-reminder-first-comment'), 'x' * 150);

      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      final tikTok = settingsFor(fixture.posts.single, 'TIKTOK');
      expect(tikTok['publishMode'], 'DIRECT_POST');
      expect(tikTok['disableComment'], isFalse);
      expect(tikTok['firstComment'], 'x' * 150);
      expect(tester.takeException(), isNull);
    });
  });
}
