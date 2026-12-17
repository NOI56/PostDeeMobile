import 'dart:io';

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
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// Automatic first comment on Instagram professional and Facebook Pages
// (round 2, 2026-12-17): the caption step offers the first comment for an
// automatic Instagram or Facebook channel whose connection says
// `firstCommentEnabled`, review shows it, and the send gives it to that
// channel. The note to self stays with reminder channels.

final _rev = 'a' * 64;

const _automaticHelperThai = 'PostDee คอมเมนต์ให้เองทันทีหลังโพสต์ขึ้น';
const _bothHelperThai =
    'ช่องทางอัตโนมัติ PostDee คอมเมนต์ให้เอง ส่วนช่องทางแจ้งเตือน คัดลอกไปวางเองหลังโพสต์';
const _reminderHelperThai = 'หลังโพสต์เสร็จ คัดลอกคอมเมนต์นี้ไปวางใต้โพสต์ได้';
const _titleThai = 'สำหรับช่องทางแจ้งเตือน';
const _notAvailableThai =
    'คอมเมนต์แรกอัตโนมัติยังใช้กับบัญชีนี้ไม่ได้ ลบคอมเมนต์แรกแล้วลองอีกครั้ง';

const _automaticHelper =
    'PostDee posts this comment for you right after the post goes up.';
const _bothHelper =
    'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.';
const _reminderHelper =
    'After you post, you can copy this comment and paste it under your post.';

SocialConnectionResult _automatic(String platform, String id,
        {bool firstCommentEnabled = true}) =>
    SocialConnectionResult(
      platform: platform,
      connected: true,
      connectionId: id,
      connectionRevision: _rev,
      displayName: '@$id',
      externalAccountId: 'ext-$id',
      firstCommentEnabled: firstCommentEnabled,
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

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.connections) : super(locale: const Locale('th')) {
    initialVideo = makeVideo('first-comment.mp4');
  }

  List<SocialConnectionResult> connections;
  final posts = <CreatePostRequest>[];
  final recovered = <CreatePostRequest>[];
  int connectionLoads = 0;

  /// Thrown by the next createPost call while set.
  Object? postError;

  /// Thrown by every connections read while set: the app has not loaded
  /// its connections.
  Object? connectionsError;

  /// Opens [initialDraftId] instead of a new clip once set.
  bool reopen = false;

  @override
  UploaderScreen screen() => UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialDraftId: reopen ? initialDraftId : null,
      initialVideoPath: reopen ? null : initialVideo!.path,
      initialVideoName: reopen ? null : initialVideo!.name,
      initialVideoSizeBytes: reopen ? null : initialVideo!.sizeBytes,
      initialVideoWidth: reopen ? null : initialVideo!.width,
      initialVideoHeight: reopen ? null : initialVideo!.height,
      initialVideoDurationSeconds:
          reopen ? null : initialVideo!.durationSeconds,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => quota,
      loadPostQuota: () async => quota,
      loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120)),
      loadSocialConnections: () async {
        connectionLoads++;
        final error = connectionsError;
        if (error != null) throw error;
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
          videoS3Key: 'uploads/first-comment/video.mp4',
          storageProvider: 'mock'),
      uploadVideoFile: (_, __) async {},
      createPost: (request) async {
        posts.add(request);
        final error = postError;
        if (error != null) {
          postError = null;
          throw error;
        }
        return QueuedPostResult(
            id: 'post-${posts.length}',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED');
      },
      recoverPostSubmission: (request) async {
        recovered.add(request);
        // Not found: the draft and its upload stay for another look.
        return null;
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

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = _key(key);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openChannels(WidgetTester tester, _Fixture fixture) async {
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

Future<void> _choose(WidgetTester tester, String platform) async {
  await _tap(tester, _key('uploader-platform-$platform'));
  await answerChannelSettingsSheets(tester);
}

Map<String, Object?> _settingsFor(CreatePostRequest post, String platform) =>
    Map<String, Object?>.from(post.platformSettings[platform] as Map);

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
    Future<void> pumpCard(WidgetTester tester, FirstCommentTargets targets,
        {bool showTitle = true}) async {
      _phoneSize(tester);
      await tester.pumpWidget(_englishApp(ReminderPostTextsCard(
        firstComment: '',
        note: '',
        targets: targets,
        showTitle: showTitle,
        keyPrefix: 'card',
        onFirstCommentChanged: (_) {},
        onNoteChanged: (_) {},
      )));
      await tester.pumpAndSettle();
    }

    testWidgets('automatic channels only: no title, no note, their helper',
        (tester) async {
      await pumpCard(tester, FirstCommentTargets.automatic);
      expect(_text('For reminder channels'), findsNothing);
      expect(_text('First comment'), findsOneWidget);
      expect(_text(_automaticHelper), findsOneWidget);
      expect(_text(_reminderHelper), findsNothing);
      expect(_key('card-note'), findsNothing);
      expect(_text('Note to self'), findsNothing);
      expect(_text('0/2196'), findsOneWidget);
    });

    testWidgets('both kinds: no title, the note, the combined helper',
        (tester) async {
      await pumpCard(tester, FirstCommentTargets.both);
      expect(_text('For reminder channels'), findsNothing);
      expect(_text(_bothHelper), findsOneWidget);
      expect(_key('card-note'), findsOneWidget);
      expect(_text('Note to self'), findsOneWidget);
    });

    testWidgets('reminder channels only keep round 1', (tester) async {
      await pumpCard(tester, FirstCommentTargets.reminder);
      expect(_text('For reminder channels'), findsOneWidget);
      expect(_text(_reminderHelper), findsOneWidget);
      expect(_key('card-note'), findsOneWidget);
      expect(_text('0/2196'), findsOneWidget);
      expect(_text('0/1000'), findsOneWidget);

      await pumpCard(tester, FirstCommentTargets.reminder, showTitle: false);
      expect(_text('For reminder channels'), findsNothing);
    });
  });

  group('review list', () {
    Future<void> pumpList(WidgetTester tester, List<SocialPlatform> platforms,
        {Set<SocialPlatform> automatic = const {},
        String comment = ' Comment ',
        String note = 'Note'}) async {
      _phoneSize(tester);
      await tester.pumpWidget(_englishApp(PublishReviewChannelList(
        platforms: platforms,
        platformSettings: PlatformPublishSettings(
            facebookPublishMode: FacebookPublishMode.publish,
            firstComment: comment,
            reminderNote: note),
        connectionDisplayNames: {
          for (final platform in platforms) platform: 'Shop',
        },
        automaticFirstCommentPlatforms: automatic,
      )));
      await tester.pumpAndSettle();
    }

    testWidgets('an automatic channel shows the comment without title or note',
        (tester) async {
      await pumpList(tester, const [SocialPlatform.instagramReels],
          automatic: {SocialPlatform.instagramReels});
      expect(_key('publish-review-reminder-texts'), findsOneWidget);
      expect(
          tester
              .widget<Text>(_key('publish-review-reminder-first-comment'))
              .data,
          'Comment');
      expect(_key('publish-review-reminder-note'), findsNothing);
      expect(_text('For reminder channels'), findsNothing);
      expect(_text('First comment'), findsOneWidget);
    });

    testWidgets('a channel whose connection does not say so shows nothing',
        (tester) async {
      await pumpList(tester, const [
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      ]);
      expect(_key('publish-review-reminder-texts'), findsNothing);
      expect(_key('publish-review-reminder-first-comment'), findsNothing);
      // Named for a channel that is not posted to: nothing either.
      await pumpList(tester, const [SocialPlatform.facebookReels],
          automatic: {SocialPlatform.instagramReels});
      expect(_key('publish-review-reminder-first-comment'), findsNothing);
    });

    testWidgets('both kinds show the comment and the note without a title',
        (tester) async {
      await pumpList(tester, const [
        SocialPlatform.facebookReels,
        SocialPlatform.facebookGroup,
      ], automatic: {
        SocialPlatform.facebookReels
      });
      expect(_text('For reminder channels'), findsNothing);
      expect(_key('publish-review-reminder-first-comment'), findsOneWidget);
      expect(tester.widget<Text>(_key('publish-review-reminder-note')).data,
          'Note');
    });

    testWidgets('automatic only with just a note shows nothing',
        (tester) async {
      await pumpList(tester, const [SocialPlatform.instagramReels],
          automatic: {SocialPlatform.instagramReels}, comment: '  ');
      expect(_key('publish-review-reminder-first-comment'), findsNothing);
      expect(_key('publish-review-reminder-note'), findsNothing);
      expect(_text('First comment'), findsNothing);
    });

    testWidgets('reminder channels alone keep the title', (tester) async {
      await pumpList(tester, const [SocialPlatform.instagramPersonal],
          automatic: {SocialPlatform.instagramReels});
      expect(_text('For reminder channels'), findsOneWidget);
      expect(_key('publish-review-reminder-note'), findsOneWidget);
    });
  });

  group('create post', () {
    testWidgets('an Instagram account that takes it: field, review and send',
        (tester) async {
      final fixture = _Fixture([_automatic('INSTAGRAM_REELS', 'ig1')]);
      await _openChannels(tester, fixture);
      await _choose(tester, 'INSTAGRAM_REELS');
      await goToUploaderStep(tester, 1);
      expect(_key('uploader-reminder-post-texts'), findsOneWidget);
      expect(_text(_titleThai), findsNothing);
      expect(_text('คอมเมนต์แรก'), findsOneWidget);
      expect(_text(_automaticHelperThai), findsOneWidget);
      expect(_text(_reminderHelperThai), findsNothing);
      expect(_key('uploader-reminder-note'), findsNothing);
      expect(_text('0/2196'), findsOneWidget);
      await _type(tester, 'uploader-reminder-first-comment', '  ราคา 199  ');

      await goToUploaderStep(tester, 3);
      expect(
          tester
              .widget<Text>(_key('publish-review-reminder-first-comment'))
              .data,
          'ราคา 199');
      expect(_key('publish-review-reminder-note'), findsNothing);
      expect(_text(_titleThai), findsNothing);

      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      final settings = _settingsFor(fixture.posts.single, 'INSTAGRAM_REELS');
      expect(settings['firstComment'], 'ราคา 199');
      expect(settings.containsKey('note'), isFalse);
      expect(fixture.posts.single.caption, 'caption');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'an account whose server does not say so (an older server) never '
        'gets it', (tester) async {
      final fixture = _Fixture([
        _automatic('INSTAGRAM_REELS', 'ig1', firstCommentEnabled: false),
        _reminder(ReminderAccountKind.personal, 'rem-ig'),
      ]);
      await _openChannels(tester, fixture);
      // Written while a reminder channel was chosen...
      await _choose(tester, 'INSTAGRAM_PERSONAL');
      await goToUploaderStep(tester, 1);
      await _type(tester, 'uploader-reminder-first-comment', 'ราคา 199');
      // ...then only the automatic account is left.
      await goToUploaderStep(tester, 2);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
      await _choose(tester, 'INSTAGRAM_REELS');
      await goToUploaderStep(tester, 1);
      expect(_key('uploader-reminder-post-texts'), findsNothing);

      await goToUploaderStep(tester, 3);
      expect(_key('publish-review-reminder-first-comment'), findsNothing);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      final settings = _settingsFor(fixture.posts.single, 'INSTAGRAM_REELS');
      expect(settings.containsKey('firstComment'), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a Facebook Page with a reminder channel: both helpers, and each post '
        'gets its share', (tester) async {
      final fixture = _Fixture([
        _automatic('FACEBOOK_REELS', 'fb1'),
        _reminder(ReminderAccountKind.group, 'rem-fbg'),
      ]);
      await _openChannels(tester, fixture);
      await _choose(tester, 'FACEBOOK_REELS');
      await _choose(tester, 'FACEBOOK_GROUP');
      await goToUploaderStep(tester, 1);
      expect(_text(_titleThai), findsNothing);
      expect(_text(_bothHelperThai), findsOneWidget);
      expect(_key('uploader-reminder-note'), findsOneWidget);
      await _type(tester, 'uploader-reminder-first-comment', ' ทัก LINE ');
      await _type(tester, 'uploader-reminder-note', 'เพลงฮิต');

      await goToUploaderStep(tester, 3);
      expect(_text(_titleThai), findsNothing);
      expect(_key('publish-review-reminder-first-comment'), findsOneWidget);
      expect(_key('publish-review-reminder-note'), findsOneWidget);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();

      expect(fixture.posts, hasLength(2));
      final byPlatform = {
        for (final post in fixture.posts) post.platforms.single: post,
      };
      expect(byPlatform['FACEBOOK_GROUP']!.platformSettings, {
        'FACEBOOK_GROUP': {'firstComment': 'ทัก LINE', 'note': 'เพลงฮิต'},
      });
      final facebook =
          _settingsFor(byPlatform['FACEBOOK_REELS']!, 'FACEBOOK_REELS');
      expect(facebook['firstComment'], 'ทัก LINE');
      expect(facebook.containsKey('note'), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reminder channels alone keep the round 1 card',
        (tester) async {
      final fixture = _Fixture([
        _automatic('INSTAGRAM_REELS', 'ig1'),
        _reminder(ReminderAccountKind.personal, 'rem-ig'),
      ]);
      await _openChannels(tester, fixture);
      await _choose(tester, 'INSTAGRAM_PERSONAL');
      await goToUploaderStep(tester, 1);
      expect(_text(_titleThai), findsOneWidget);
      expect(_text(_reminderHelperThai), findsOneWidget);
      expect(_key('uploader-reminder-note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a refusal from the server explains itself and reloads the channels',
        (tester) async {
      final fixture = _Fixture([_automatic('INSTAGRAM_REELS', 'ig1')])
        ..postError = const ApiException('raw server text',
            statusCode: 409, code: 'FIRST_COMMENT_NOT_AVAILABLE');
      await _openChannels(tester, fixture);
      await _choose(tester, 'INSTAGRAM_REELS');
      await goToUploaderStep(tester, 1);
      await _type(tester, 'uploader-reminder-first-comment', 'ราคา 199');
      await goToUploaderStep(tester, 3);
      final loadsBefore = fixture.connectionLoads;
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();

      expect(fixture.posts, hasLength(1));
      expect(_key('postdee-system-status-sheet'), findsOneWidget);
      expect(_text(_notAvailableThai), findsWidgets);
      expect(find.textContaining('raw server text'), findsNothing);
      expect(fixture.connectionLoads, greaterThan(loadsBefore));
      expect(tester.takeException(), isNull);
    });
  });

  group('recovery', () {
    // A send records which automatic channels got the comment with the
    // draft, so looking the send up again (after a crash or a lost answer,
    // often before the connections load) repeats exactly what was sent.
    Future<String> sendAndLoseTheAnswer(
        WidgetTester tester, _Fixture fixture) async {
      await goToUploaderStep(tester, 3);
      await _tap(tester, _key('publish-review-confirm'));
      await tester.pumpAndSettle();
      expect(fixture.posts, hasLength(1));
      final draft = fixture.store.drafts.values.single;
      expect(draft.uploadedMedia, isNotNull);
      return draft.id;
    }

    Future<CreatePostRequest> reopenAndRecover(
        WidgetTester tester, _Fixture fixture, String draftId) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      fixture
        ..initialDraftId = draftId
        ..reopen = true;
      await fixture.mount(tester);
      final before = fixture.recovered.length;
      await _tap(tester, _key('uploader-recover-submission'));
      expect(fixture.recovered.length, greaterThan(before));
      return fixture.recovered.last;
    }

    testWidgets(
        'repeats the comment the send carried before the connections load '
        'and after the account stops taking it', (tester) async {
      final fixture = _Fixture([_automatic('INSTAGRAM_REELS', 'ig1')])
        ..postError = const SocketException('answer lost after commit');
      await _openChannels(tester, fixture);
      await _choose(tester, 'INSTAGRAM_REELS');
      await goToUploaderStep(tester, 1);
      await _type(tester, 'uploader-reminder-first-comment', 'ราคา 199');
      final draftId = await sendAndLoseTheAnswer(tester, fixture);
      final sent = fixture.posts.single;
      expect(_settingsFor(sent, 'INSTAGRAM_REELS')['firstComment'], 'ราคา 199');
      expect(
          fixture.store.drafts[draftId]!.platformSettings
              .firstCommentAutomaticPlatforms,
          {SocialPlatform.instagramReels});

      // The app restarts and its connections cannot be read yet.
      fixture.connectionsError = StateError('connections not loaded');
      final early = await reopenAndRecover(tester, fixture, draftId);
      expect(early.clientRequestId, sent.clientRequestId);
      expect(early.platformSettings, sent.platformSettings);

      // The account no longer takes automatic first comments.
      fixture
        ..connectionsError = null
        ..connections = [
          _automatic('INSTAGRAM_REELS', 'ig1', firstCommentEnabled: false)
        ];
      final later = await reopenAndRecover(tester, fixture, draftId);
      expect(later.platformSettings, sent.platformSettings);
      expect(fixture.posts, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a send that recorded no channel (as every draft from before the '
        'record) recovers without the comment', (tester) async {
      final fixture = _Fixture([
        _automatic('INSTAGRAM_REELS', 'ig1', firstCommentEnabled: false),
        _reminder(ReminderAccountKind.personal, 'rem-ig'),
      ])
        ..postError = const SocketException('answer lost after commit');
      await _openChannels(tester, fixture);
      await _choose(tester, 'INSTAGRAM_PERSONAL');
      await goToUploaderStep(tester, 1);
      await _type(tester, 'uploader-reminder-first-comment', 'ราคา 199');
      await goToUploaderStep(tester, 2);
      await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
      await _choose(tester, 'INSTAGRAM_REELS');
      final draftId = await sendAndLoseTheAnswer(tester, fixture);
      final sent = fixture.posts.single;
      expect(_settingsFor(sent, 'INSTAGRAM_REELS').containsKey('firstComment'),
          isFalse);
      final saved = fixture.store.drafts[draftId]!.platformSettings;
      expect(saved.firstComment, 'ราคา 199');
      expect(saved.toDraftJson().containsKey('firstCommentAutomaticPlatforms'),
          isFalse);

      // The account now takes automatic first comments; the send did not.
      fixture.connections = [_automatic('INSTAGRAM_REELS', 'ig1')];
      final recovered = await reopenAndRecover(tester, fixture, draftId);
      expect(recovered.platformSettings, sent.platformSettings);
      expect(
          _settingsFor(recovered, 'INSTAGRAM_REELS')
              .containsKey('firstComment'),
          isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'one post per channel: each channel\'s look-up repeats what it sent',
        (tester) async {
      final fixture = _Fixture([
        _automatic('FACEBOOK_REELS', 'fb1'),
        _reminder(ReminderAccountKind.group, 'rem-fbg'),
      ])
        ..postError = const SocketException('answer lost after commit');
      await _openChannels(tester, fixture);
      await _choose(tester, 'FACEBOOK_REELS');
      await _choose(tester, 'FACEBOOK_GROUP');
      await goToUploaderStep(tester, 1);
      await _type(tester, 'uploader-reminder-first-comment', 'ทัก LINE');
      final draftId = await sendAndLoseTheAnswer(tester, fixture);
      final sent = fixture.posts.single;

      fixture.connectionsError = StateError('connections not loaded');
      await reopenAndRecover(tester, fixture, draftId);
      final byClientId = {
        for (final request in fixture.recovered)
          request.clientRequestId: request,
      };
      expect(byClientId[sent.clientRequestId]?.platformSettings,
          sent.platformSettings);
      final facebook = fixture.recovered
          .where((request) => request.platforms.single == 'FACEBOOK_REELS')
          .single;
      expect(
          _settingsFor(facebook, 'FACEBOOK_REELS')['firstComment'], 'ทัก LINE');
      expect(tester.takeException(), isNull);
    });
  });
}
