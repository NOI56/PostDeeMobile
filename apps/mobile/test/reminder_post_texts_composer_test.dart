import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart'
    show VideoEnglishFixture, videoEnglishOwner;

// First comment and note to self on the create-post caption step (reminder
// channels, 2026-12-17): shown while a reminder channel is chosen, saved
// with the draft, shown once in review, and sent to every reminder post the
// draft makes; automatic channels never get them.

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

class _Fixture extends VideoEnglishFixture {
  _Fixture(this.connections) : super(locale: const Locale('th')) {
    initialVideo = makeVideo('reminder.mp4');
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
          videoS3Key: 'uploads/reminder/video.mp4',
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

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(_key(key)).controller!.text;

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

void _leaveApp(WidgetTester tester) {
  final binding = tester.binding;
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
}

void _returnToApp(WidgetTester tester) {
  final binding = tester.binding;
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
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

  testWidgets(
      'the fields show only while a reminder channel is chosen and keep '
      'what was typed', (tester) async {
    final fixture = _Fixture([
      _reminder(ReminderAccountKind.personal, 'rem-ig'),
      _reminder(ReminderAccountKind.group, 'rem-fb'),
    ]);
    await _openChannels(tester, fixture);
    await goToUploaderStep(tester, 1);
    expect(_key('uploader-reminder-post-texts'), findsNothing);

    await goToUploaderStep(tester, 2);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 1);
    expect(_key('uploader-reminder-post-texts'), findsOneWidget);
    expect(_text('สำหรับช่องทางแจ้งเตือน'), findsOneWidget);
    expect(_text('คอมเมนต์แรก'), findsOneWidget);
    expect(_text('โน้ตถึงตัวเอง'), findsOneWidget);
    expect(_text('หลังโพสต์เสร็จ คัดลอกคอมเมนต์นี้ไปวางใต้โพสต์ได้'),
        findsOneWidget);
    expect(_text('โน้ตนี้เห็นแค่คุณ ไม่ถูกโพสต์ออกไป'), findsOneWidget);
    expect(_text('0/2200'), findsOneWidget);
    expect(_text('0/1000'), findsOneWidget);

    await _type(tester, 'uploader-reminder-first-comment', 'ราคา 199 บาท');
    await _type(tester, 'uploader-reminder-note', 'ใช้เพลงฮิต');
    expect(
        tester
            .widget<Text>(_key('uploader-reminder-first-comment-counter'))
            .data,
        '${'ราคา 199 บาท'.length}/2200');
    expect(tester.widget<Text>(_key('uploader-reminder-note-counter')).data,
        '${'ใช้เพลงฮิต'.length}/1000');

    // Unticking the last reminder channel hides the fields, not the texts.
    await goToUploaderStep(tester, 2);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_GROUP'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_GROUP'));
    await goToUploaderStep(tester, 1);
    expect(_key('uploader-reminder-post-texts'), findsNothing);

    await goToUploaderStep(tester, 2);
    await _tap(tester, _key('uploader-platform-FACEBOOK_GROUP'));
    await goToUploaderStep(tester, 1);
    expect(
        _fieldText(tester, 'uploader-reminder-first-comment'), 'ราคา 199 บาท');
    expect(_fieldText(tester, 'uploader-reminder-note'), 'ใช้เพลงฮิต');
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing stops at the limit counted in code units',
      (tester) async {
    final fixture = _Fixture([
      _reminder(ReminderAccountKind.personal, 'rem-ig'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 1);

    // "กิ" is one character on screen but two code units.
    await _type(tester, 'uploader-reminder-note', 'กิ' * 700);
    expect(_fieldText(tester, 'uploader-reminder-note').length,
        reminderNoteMaxLength);
    expect(tester.widget<Text>(_key('uploader-reminder-note-counter')).data,
        '1000/1000');
    await _type(tester, 'uploader-reminder-first-comment', 'x' * 2300);
    expect(_fieldText(tester, 'uploader-reminder-first-comment').length,
        reminderFirstCommentMaxLength);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving the app saves the texts with the draft', (tester) async {
    final fixture = _Fixture([
      _reminder(ReminderAccountKind.personal, 'rem-ig'),
    ]);
    addTearDown(() => _returnToApp(tester));
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await goToUploaderStep(tester, 1);
    await _type(tester, 'uploader-reminder-first-comment', 'LINE @shop');
    await _type(tester, 'uploader-reminder-note', 'Song A');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    _leaveApp(tester);
    await tester.pump();
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();

    final saved = fixture.store.drafts.values.single.platformSettings;
    expect(saved.reminderFirstComment, 'LINE @shop');
    expect(saved.reminderNote, 'Song A');
  });

  testWidgets(
      'review shows the texts once, and a mixed send gives them to the '
      'reminder post only', (tester) async {
    final fixture = _Fixture([
      _reminder(ReminderAccountKind.personal, 'rem-ig'),
      _automatic('FACEBOOK_REELS', 'fb1'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-INSTAGRAM_PERSONAL'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_REELS'));
    await answerChannelSettingsSheets(tester);
    await goToUploaderStep(tester, 1);
    await _type(
        tester, 'uploader-reminder-first-comment', '  ราคา 199 ทัก LINE  ');
    await _type(tester, 'uploader-reminder-note', '\nใช้เพลงฮิต\n');

    await goToUploaderStep(tester, 3);
    expect(_key('publish-review-reminder-texts'), findsOneWidget);
    expect(
        tester.widget<Text>(_key('publish-review-reminder-first-comment')).data,
        'ราคา 199 ทัก LINE');
    expect(tester.widget<Text>(_key('publish-review-reminder-note')).data,
        'ใช้เพลงฮิต');

    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts, hasLength(2));
    final byPlatform = {
      for (final post in fixture.posts) post.platforms.single: post,
    };
    expect(byPlatform['INSTAGRAM_PERSONAL']!.platformSettings, {
      'INSTAGRAM_PERSONAL': {
        'firstComment': 'ราคา 199 ทัก LINE',
        'note': 'ใช้เพลงฮิต',
      },
    });
    final facebook = byPlatform['FACEBOOK_REELS']!.platformSettings;
    expect(facebook.keys, ['FACEBOOK_REELS']);
    final facebookSettings = facebook['FACEBOOK_REELS'] as Map;
    expect(facebookSettings.containsKey('firstComment'), isFalse);
    expect(facebookSettings.containsKey('note'), isFalse);
    // Neither text is ever part of the caption.
    for (final post in fixture.posts) {
      expect(post.caption, 'caption');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('reminder channels alone send the texts to each of them',
      (tester) async {
    final fixture = _Fixture([
      _reminder(ReminderAccountKind.profile, 'rem-fbp'),
      _reminder(ReminderAccountKind.group, 'rem-fbg'),
    ]);
    await _openChannels(tester, fixture);
    await _tap(tester, _key('uploader-platform-FACEBOOK_PROFILE'));
    await _tap(tester, _key('uploader-platform-FACEBOOK_GROUP'));
    await goToUploaderStep(tester, 1);
    await _type(tester, 'uploader-reminder-first-comment', 'Comment');

    await goToUploaderStep(tester, 3);
    // Only the text that was written shows.
    expect(_key('publish-review-reminder-first-comment'), findsOneWidget);
    expect(_key('publish-review-reminder-note'), findsNothing);
    await _tap(tester, _key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(fixture.posts.single.platformSettings, {
      'FACEBOOK_PROFILE': {'firstComment': 'Comment'},
      'FACEBOOK_GROUP': {'firstComment': 'Comment'},
    });
  });

  group('review', () {
    Future<void> pumpList(WidgetTester tester, List<SocialPlatform> platforms,
        PlatformPublishSettings settings) async {
      _phoneSize(tester);
      await tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: PostDeeLocalizations.supportedLocales,
          home: Scaffold(
              body: SingleChildScrollView(
                  child: PublishReviewChannelList(
            platforms: platforms,
            platformSettings: settings,
            connectionDisplayNames: {
              for (final platform in platforms) platform: 'Shop',
            },
          )))));
      await tester.pumpAndSettle();
    }

    testWidgets('shows nothing without texts or without a reminder channel',
        (tester) async {
      await pumpList(tester, const [SocialPlatform.instagramPersonal],
          const PlatformPublishSettings(reminderFirstComment: '   '));
      expect(_key('publish-review-reminder-texts'), findsOneWidget);
      expect(find.text('For reminder channels'), findsNothing);
      expect(_key('publish-review-reminder-first-comment'), findsNothing);

      await pumpList(
          tester,
          const [SocialPlatform.instagramReels],
          const PlatformPublishSettings(
              reminderFirstComment: 'Comment', reminderNote: 'Note'));
      expect(_key('publish-review-reminder-texts'), findsNothing);
      expect(_key('publish-review-reminder-first-comment'), findsNothing);
      expect(_key('publish-review-reminder-note'), findsNothing);
    });

    testWidgets('shows the texts once for several reminder channels',
        (tester) async {
      await pumpList(
          tester,
          const [
            SocialPlatform.instagramPersonal,
            SocialPlatform.facebookGroup,
          ],
          const PlatformPublishSettings(
              reminderFirstComment: 'Comment', reminderNote: 'Note'));
      expect(find.text('For reminder channels'), findsOneWidget);
      expect(find.text('First comment'), findsOneWidget);
      expect(find.text('Note to self'), findsOneWidget);
      expect(tester.widget<Text>(_key('publish-review-reminder-note')).data,
          'Note');
      expect(
          tester
              .widget<Text>(_key('publish-review-reminder-first-comment'))
              .maxLines,
          4);
    });
  });

  group('clip set', () {
    const groupId = 'reminder-set';
    const sourceId = 'reminder-set-source';
    const partIds = ['reminder-set-part-1', 'reminder-set-part-2'];

    Future<VideoEnglishFixture> openSet(WidgetTester tester) async {
      final fixture = VideoEnglishFixture(locale: const Locale('th'))
        ..initialDraftId = sourceId;
      addTearDown(fixture.dispose);
      addTearDown(() async {
        _returnToApp(tester);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
      await tester.binding.setSurfaceSize(const Size(430, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime.now().toUtc();
      for (final id in [sourceId, ...partIds]) {
        final video = fixture.makeVideo('$id.mp4', duration: 10);
        await fixture.store.saveDraft(PublishDraftSaveRequest(
            id: id,
            createdAt: now,
            updatedAt: now,
            videoFile: File(video.path),
            videoName: video.name,
            videoSizeBytes: video.sizeBytes,
            videoWidth: 1080,
            videoHeight: 1920,
            caption: 'Shared caption',
            aiGuidance: '',
            watermarkEnabled: false,
            platformApiValues: const {'INSTAGRAM_PERSONAL'},
            // The split copied the source's texts into every part.
            platformSettings: id == sourceId
                ? const PlatformPublishSettings()
                : const PlatformPublishSettings(
                    reminderFirstComment: 'Old comment',
                    reminderNote: 'Old note'),
            clipGroupId: groupId,
            isClipGroupSource: id == sourceId));
      }
      await fixture.store.saveClipGroup(
          ClipGroupDraft(
              id: groupId,
              ownerUserId: videoEnglishOwner,
              sourceDraftId: sourceId,
              title: 'Saved group',
              sharedCaption: 'Shared caption',
              deliveryMode: ClipGroupDeliveryMode.immediate,
              createdAt: now,
              updatedAt: now,
              items: [
                for (var index = 0; index < partIds.length; index++)
                  ClipGroupItem(
                      draftId: partIds[index],
                      index: index,
                      sourceStartSeconds: index * 10,
                      sourceEndSeconds: (index + 1) * 10,
                      platformApiValues: const {'INSTAGRAM_PERSONAL'})
              ]),
          expectedRevision: null);
      await fixture.mount(tester);
      expect(_key('uploader-step-caption'), findsOneWidget);
      return fixture;
    }

    testWidgets(
        'the set shows its parts\' texts and saves an edit to every part',
        (tester) async {
      final fixture = await openSet(tester);
      expect(_key('uploader-reminder-post-texts'), findsOneWidget);
      expect(
          _fieldText(tester, 'uploader-reminder-first-comment'), 'Old comment');
      expect(_fieldText(tester, 'uploader-reminder-note'), 'Old note');

      await _type(tester, 'uploader-reminder-first-comment', 'New comment');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      _leaveApp(tester);
      await tester.pump();
      await tester.pump();
      _returnToApp(tester);
      await tester.pumpAndSettle();

      for (final id in partIds) {
        final settings = fixture.store.drafts[id]!.platformSettings;
        expect(settings.reminderFirstComment, 'New comment', reason: id);
        expect(settings.reminderNote, 'Old note', reason: id);
        expect(
            settings.toApiJson(
                selectedPlatforms: {SocialPlatform.instagramPersonal}),
            {
              'INSTAGRAM_PERSONAL': {
                'firstComment': 'New comment',
                'note': 'Old note',
              },
            },
            reason: id);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
