import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';
import 'package:postdee_mobile/features/uploader/long_clip_guide_store.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;
import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;
import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'video_trim_screen_test.dart' show videoTrimTestPng;

const _owner = 'long-clip-seller';
const _draftId = 'long-clip-draft';
const _settings = PlatformPublishSettings(
  facebookPublishMode: FacebookPublishMode.pageDraft,
  youtubeTitle: 'คลิปยาว',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
);
const _allRows = [
  'TIKTOK',
  'FACEBOOK_REELS',
  'INSTAGRAM_REELS',
  'YOUTUBE_SHORTS',
  'THREADS',
];

final _now = DateTime(2026, 12, 6, 10);

SubscriptionStatusResult _subscription() => const SubscriptionStatusResult(
      userId: _owner,
      plan: 'PRO',
      status: 'ACTIVE',
      monthlyPostLimit: 250,
      usedPostsThisMonth: 0,
      remainingPostsThisMonth: 250,
      availablePostUnits: 250,
      canSchedule: true,
      canUseAiCaptions: false,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
    );

class _MemoryGuideStore implements LongClipGuideStore {
  final seen = <String>{};
  final marks = <String>[];

  /// Holds the answer back until completed.
  Completer<void>? gate;

  @override
  Future<bool> hasSeen(String ownerUserId) async {
    await gate?.future;
    return seen.contains(ownerUserId);
  }

  @override
  Future<void> markSeen(String ownerUserId) async {
    marks.add(ownerUserId);
    seen.add(ownerUserId);
  }
}

class _Harness {
  _Harness(this.root);

  final Directory root;
  final store = TestPublishDraftStore(ownerUserId: _owner);
  late final File video = File('${root.path}/long-clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 3));
  double duration = 252;
  String locale = 'th';

  /// The app's own theme, for tests that measure text as it is drawn.
  ThemeData? theme;

  /// Connected channels, as API values.
  List<String> connected = const ['TIKTOK', 'FACEBOOK_REELS'];
  LongClipGuideStore? guideStore;

  /// Holds every post credits answer back until completed.
  Completer<void>? quotaGate;

  /// Clips "เปลี่ยนคลิป" hands back, in order.
  final picks = <PickedVideoFile>[];
  final player = PreviewEnglishPlatform()
    ..duration = const Duration(seconds: 252);

  PublishDraftSaveRequest _request(Set<String> platforms,
          {PublishDraftUploadedMedia? uploadedMedia}) =>
      PublishDraftSaveRequest(
        id: _draftId,
        createdAt: _now.toUtc(),
        updatedAt: _now.toUtc(),
        videoFile: video,
        videoName: 'long-clip.mp4',
        videoSizeBytes: 512,
        videoWidth: 1080,
        videoHeight: 1920,
        caption: 'คลิปยาว',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: platforms,
        platformSettings: _settings,
        uploadedMedia: uploadedMedia,
      );

  Future<void> seed({
    Set<String> platforms = const {'TIKTOK', 'FACEBOOK_REELS'},
    bool uploaded = false,
  }) async {
    var request = _request(platforms);
    if (uploaded) {
      request = _request(platforms,
          uploadedMedia: PublishDraftUploadedMedia.fromVideos(
              mediaContentFingerprint: testPublishMediaFingerprint(request),
              videos: [
                PublishDraftUploadedVideo(
                    videoS3Key: 'uploads/earlier-whole.mp4',
                    videoPreparationPolicy: tikTokVideoPreparationPolicy,
                    videoDurationSeconds: duration),
              ]));
    }
    await store.saveDraft(request);
    store.savedRequests.clear();
  }

  Future<PublishMediaMetadata> _probe(File file) async => PublishMediaMetadata(
        durationSeconds: duration,
        width: 1080,
        height: 1920,
        sizeBytes: file.lengthSync(),
        hasVideo: true,
        hasAudio: true,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 30,
        sampleRate: 48000,
        channels: 2,
        container: 'mov,mp4,m4a,3gp,3g2,mj2',
      );

  Widget app() => MaterialApp(
        theme: theme,
        locale: Locale(locale),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: _draftId,
            enableRevenueCatBilling: false,
            longClipGuideStore: guideStore,
            now: () => _now,
            probePublishMedia: _probe,
            trimFrameSource: (file, timeMs) async => videoTrimTestPng,
            prepareTikTokVideo: (request) async => TikTokPreparedVideoResult(
              file: request.inputFile,
              fileName: request.fileName,
              sizeBytes: request.inputFile.lengthSync(),
              width: 1080,
              height: 1920,
              durationSeconds: duration,
              cleanup: () async {},
            ),
            readVideoMetadata: (path) async => VideoDimensions(
                width: 1080, height: 1920, durationSeconds: duration),
            pickVideo: () async => picks.isEmpty ? null : picks.removeAt(0),
            loadSubscription: () async => _subscription(),
            loadPostQuota: () async {
              await quotaGate?.future;
              return _subscription();
            },
            loadSocialConnections: () async => [
              for (final platform in connected)
                SocialConnectionResult(
                    platform: platform,
                    connected: true,
                    displayName: 'Shop $platform',
                    externalAccountId: 'account-$platform'),
            ],
            loadSocialPublishingReadiness: () async => [
              for (final platform in connected)
                SocialPublishingConnectionReadiness(
                    platform: platform,
                    state: SocialPublishingState.connected),
            ],
            loadTikTokDurationOptions: () async =>
                throw const ApiException('unavailable'),
            checkPublishingReadiness: () async {},
            createUpload: (request) async =>
                throw StateError('The clip step must not upload'),
            uploadVideoFile: (upload, file) async {},
            createPost: (request) async =>
                throw StateError('The clip step must not post'),
            recoverPostSubmission: (request) async => null,
          ),
        ),
      );

  Future<void> mount(WidgetTester tester) async {
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }

  /// Mounts the draft and moves to the clip step.
  Future<void> openClipStep(WidgetTester tester) async {
    await mount(tester);
    await goToUploaderStep(tester, 0);
    await tester.pumpAndSettle();
  }
}

Future<_Harness> _harness(WidgetTester tester) async {
  final root = Directory.systemTemp.createTempSync('long-clip-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

Finder _key(String key) => find.byKey(ValueKey(key));

Finder get _box => _key('uploader-long-clip-actions');

/// The real box also while the list keeps it built below the fold.
Finder get _builtBox =>
    find.byKey(const ValueKey('uploader-long-clip-actions'), skipOffstage: false);
Finder get _card => _key('video-duration-guide');

/// The clip step's "too long" notice at the top, which names the box.
Finder get _notice => find.textContaining('ด้านล่าง หรือเลือกคลิปใหม่');
Finder get _guide => _key('long-clip-guide');

Future<Finder> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 150, scrollable: uploaderMainScroll);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  return finder;
}

/// The list's viewport ends where the Back/Next bar begins.
Rect _listRect(WidgetTester tester) => tester.getRect(_key('uploader-scroll'));

bool _fullyInList(WidgetTester tester, Finder finder) {
  final list = _listRect(tester);
  final rect = tester.getRect(finder);
  return rect.top >= list.top - 0.5 && rect.bottom <= list.bottom + 0.5;
}

void _expectFullyInList(WidgetTester tester, Finder finder, String reason) {
  expect(finder, findsOneWidget, reason: reason);
  expect(_fullyInList(tester, finder), isTrue,
      reason: '$reason: ${tester.getRect(finder)} in ${_listRect(tester)}');
}

/// A revealed box keeps the same gap above the Back/Next bar as below it,
/// when the list has content under it (the length card).
void _expectRevealed(WidgetTester tester, Finder finder, String reason) {
  _expectFullyInList(tester, finder, reason);
  expect(tester.getRect(finder).bottom,
      lessThanOrEqualTo(_listRect(tester).bottom - AppTheme.spaceMd + 0.5),
      reason: '$reason: ${tester.getRect(finder)} in ${_listRect(tester)}');
}

double _listOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(uploaderMainScroll).position.pixels;

/// A phone short enough that the box starts below the fold.
const _shortPhone = Size(430, 760);

PickedVideoFile _longPick(Directory root, String name) {
  final file = File('${root.path}/$name')
    ..writeAsBytesSync(List<int>.filled(512, 5));
  return PickedVideoFile(
      name: name,
      path: file.path,
      sizeBytes: 512,
      width: 1080,
      height: 1920,
      durationSeconds: 252);
}

List<String> _listedRows() => [
      for (final platform in _allRows)
        if (_key('video-duration-$platform').evaluate().isNotEmpty) platform,
    ];

Finder _tooLong(String platform) => find.descendant(
    of: _key('video-duration-$platform'),
    matching: find.textContaining(RegExp('ยาวเกินไป|too long')));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'long-clip-token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  group('the length card lists the chosen channels', () {
    testWidgets('only the selected rows and their own notes', (tester) async {
      final harness = await _harness(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS'];
      await harness.seed();
      await harness.openClipStep(tester);
      await _reveal(tester, _card);
      expect(_listedRows(), ['TIKTOK', 'FACEBOOK_REELS']);
      expect(_key('video-duration-note-tiktok'), findsOneWidget);
      expect(_key('video-duration-note-shorts'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('two of three connected channels selected: two rows',
        (tester) async {
      final harness = await _harness(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS'];
      await harness.seed(platforms: const {'TIKTOK', 'YOUTUBE_SHORTS'});
      await harness.openClipStep(tester);
      await _reveal(tester, _card);
      expect(_listedRows(), ['TIKTOK', 'YOUTUBE_SHORTS']);
      expect(_key('video-duration-note-shorts'), findsOneWidget);
    });

    testWidgets('the connected rows while none is selected', (tester) async {
      final harness = await _harness(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS'];
      await harness.seed(platforms: const {});
      await harness.openClipStep(tester);
      await _reveal(tester, _card);
      expect(_listedRows(), ['TIKTOK', 'FACEBOOK_REELS']);
    });

    testWidgets('all five rows while nothing is connected', (tester) async {
      final harness = await _harness(tester)..connected = const [];
      await harness.seed(platforms: const {});
      await harness.openClipStep(tester);
      await _reveal(tester, _card);
      expect(_listedRows(), _allRows);
      expect(_key('video-duration-note-tiktok'), findsOneWidget);
      expect(_key('video-duration-note-shorts'), findsOneWidget);
    });
  });

  group('the long-clip box', () {
    for (final (locale, heading) in const [
      ('th', 'คลิปนี้ยาวเกินที่ 1 ช่องทางรับได้'),
      ('en', 'This video is too long for 1 channel'),
    ]) {
      testWidgets('$locale: above the card, counting the connected channel',
          (tester) async {
        final harness = await _harness(tester)..locale = locale;
        await harness.seed();
        await harness.openClipStep(tester);
        await _reveal(tester, _box);
        expect(
            tester.getBottomLeft(_box).dy, lessThan(tester.getTopLeft(_card).dy));
        expect(
            find.descendant(
                of: _key('uploader-long-clip-heading'),
                matching: findDisplayText(heading),
                matchRoot: true),
            findsOneWidget);
        expect(
            find.descendant(
                of: _box, matching: _key('video-duration-trim-to-fit')),
            findsOneWidget);
        expect(
            find.descendant(
                of: _box, matching: _key('uploader-clip-split-open')),
            findsOneWidget);
        // The card's red rows match the count: Facebook only.
        expect(_tooLong('FACEBOOK_REELS'), findsOneWidget);
        expect(_tooLong('TIKTOK'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('trim covers only the connected over-length channels',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await harness.openClipStep(tester);
      await tester.tap(await _reveal(tester, _key('video-duration-trim-to-fit')));
      await tester.pumpAndSettle();

      expect(_key('video-trim-choice-sheet'), findsOneWidget);
      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsOneWidget);
      // Shorts is too long too, but not connected, so not listed.
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsNothing);
      expect(_key('video-trim-choice-row-TIKTOK'), findsNothing);
      expect(findDisplayText('TikTok ใช้คลิปเต็มได้'), findsOneWidget);

      final automatic = _key('video-trim-choice-automatic');
      await tester.ensureVisible(automatic);
      await tester.pumpAndSettle();
      await tester.tap(automatic);
      await tester.pumpAndSettle();

      await _reveal(tester, _key('video-duration-FACEBOOK_REELS'));
      expect(
          find.descendant(
              of: _key('video-duration-FACEBOOK_REELS'),
              matching: find.text('ตัดเหลือ 1:29.5')),
          findsOneWidget);
      // Nothing listed is too long now, so the box is gone.
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      expect(_box, findsNothing);
      expect(_tooLong('FACEBOOK_REELS'), findsNothing);
    });

    testWidgets('counts and trims only the selected channels', (tester) async {
      // Shorts is connected and too long too, but not chosen for this post.
      final harness = await _harness(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS'];
      await harness.seed();
      await harness.openClipStep(tester);
      await _reveal(tester, _box);
      expect(
          find.descendant(
              of: _key('uploader-long-clip-heading'),
              matching: findDisplayText('คลิปนี้ยาวเกินที่ 1 ช่องทางรับได้'),
              matchRoot: true),
          findsOneWidget);
      expect(_key('video-duration-YOUTUBE_SHORTS'), findsNothing);
      await tester.tap(await _reveal(tester, _key('video-duration-trim-to-fit')));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsOneWidget);
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsNothing);
    });

    testWidgets('no box when only an unconnected channel is too long',
        (tester) async {
      final harness = await _harness(tester)
        ..connected = const ['TIKTOK', 'INSTAGRAM_REELS'];
      await harness.seed(platforms: const {'TIKTOK'});
      await harness.openClipStep(tester);
      await _reveal(tester, _card);
      expect(_box, findsNothing);
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      expect(_key('uploader-clip-split-open'), findsNothing);
      for (final platform in _allRows) {
        expect(_tooLong(platform), findsNothing, reason: platform);
      }
    });

    // Full check 2026-12-23: the card listed automatic channels only, so a
    // clip too long for a reminder channel had no box, and the message named
    // the brand's automatic channel.
    group('for a reminder channel', () {
      testWidgets('offers both ways out and trims it', (tester) async {
        final harness = await _harness(tester)
          ..connected = const ['TIKTOK', 'FACEBOOK_GROUP'];
        await harness.seed(platforms: const {'FACEBOOK_GROUP'});
        await harness.openClipStep(tester);
        await _reveal(tester, _box);
        expect(_key('uploader-clip-split-open'), findsOneWidget);
        expect(_tooLong('FACEBOOK_GROUP'), findsOneWidget);
        expect(_key('video-duration-TIKTOK'), findsNothing,
            reason: 'not chosen for this post');

        await tester.tap(_key('uploader-wizard-next'));
        await tester.pumpAndSettle();
        expect(_notice, findsOneWidget);
        expect(find.textContaining('กลุ่ม Facebook ต้องใช้คลิปยาว'),
            findsOneWidget);

        await tester
            .tap(await _reveal(tester, _key('video-duration-trim-to-fit')));
        await tester.pumpAndSettle();
        expect(_key('video-trim-choice-row-FACEBOOK_GROUP'), findsOneWidget);
        final automatic = _key('video-trim-choice-automatic');
        await tester.ensureVisible(automatic);
        await tester.pumpAndSettle();
        await tester.tap(automatic);
        await tester.pumpAndSettle();
        await _reveal(tester, _key('video-duration-FACEBOOK_GROUP'));
        expect(
            find.descendant(
                of: _key('video-duration-FACEBOOK_GROUP'),
                matching: find.text('ตัดเหลือ 1:29.5')),
            findsOneWidget);
        expect(_box, findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('beside an automatic one: split says why it cannot',
          (tester) async {
        // The server takes the two kinds only as separate posts, which the
        // parts of a set cannot be; the seller hears it before the wait.
        final harness = await _harness(tester)
          ..connected = const ['TIKTOK', 'FACEBOOK_GROUP'];
        await harness.seed(platforms: const {'TIKTOK', 'FACEBOOK_GROUP'});
        await harness.openClipStep(tester);
        await _reveal(tester, _box);
        expect(_listedRows(), ['TIKTOK']);
        expect(_tooLong('FACEBOOK_GROUP'), findsOneWidget);
        await tester
            .tap(await _reveal(tester, _key('uploader-clip-split-open')));
        await tester.pumpAndSettle();
        expect(find.byType(ClipSplitScreen), findsNothing);
        expect(findDisplayText(reminderMixedSendMessage), findsOneWidget);
        // Trim to fit still works: each kind goes as its own post.
        expect(await _reveal(tester, _key('video-duration-trim-to-fit')),
            findsOneWidget);
      });
    });

    testWidgets('the split tile opens the split screen', (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await harness.openClipStep(tester);
      await tester.tap(await _reveal(tester, _key('uploader-clip-split-open')));
      await tester.pumpAndSettle();
      expect(find.byType(ClipSplitScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ClipSplitScreen), findsNothing);
      expect(_box, findsOneWidget);
    });

    group('a newly picked long clip', () {
      // Opens the clip step and scrolls back to its top, where the box is
      // below the fold of the short phone, with one long clip to pick.
      Future<_Harness> atTopWithPick(WidgetTester tester) async {
        final harness = await _harness(tester);
        await tester.binding.setSurfaceSize(_shortPhone);
        await harness.seed();
        harness.picks.add(_longPick(harness.root, 'picked-long.mp4'));
        await harness.openClipStep(tester);
        await tester.drag(uploaderMainScroll, const Offset(0, 1200));
        await tester.pumpAndSettle();
        expect(_listOffset(tester), 0);
        expect(_fullyInList(tester, _builtBox), isFalse,
            reason: 'the box starts below the fold');
        return harness;
      }

      Future<void> pickClip(WidgetTester tester) async {
        await tester.tap(_key('uploader-video-preview-picker'));
        await tester.pump();
        await tester.pump();
      }

      testWidgets('brings the box fully into view once', (tester) async {
        await atTopWithPick(tester);
        await pickClip(tester);
        await tester.pumpAndSettle();
        expect(find.text('picked-long.mp4'), findsWidgets);
        _expectRevealed(tester, _builtBox, 'after the pick');

        // The seller scrolls back up; later rebuilds and coming back to
        // the clip step leave the list where they put it.
        await tester.drag(uploaderMainScroll, const Offset(0, 1200));
        await tester.pumpAndSettle();
        expect(_listOffset(tester), 0);
        await goToUploaderStep(tester, 1);
        await tester.pumpAndSettle();
        await goToUploaderStep(tester, 0);
        await tester.pumpAndSettle();
        expect(_listOffset(tester), 0);
        expect(_fullyInList(tester, _builtBox), isFalse);
      });

      // The cause of the short reveal (2026-12-06): a new clip reloads the
      // post credits, and their line above the box grows from one line of
      // "loading" text to the credits strip after the box appeared.
      testWidgets('waits for the post credits above it, then reveals it',
          (tester) async {
        final harness = await atTopWithPick(tester);
        harness.quotaGate = Completer<void>();
        await pickClip(tester);
        expect(_key('uploader-post-quota-loading'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
        expect(_listOffset(tester), 0);

        harness.quotaGate!.complete();
        await tester.pumpAndSettle();
        expect(_key('uploader-post-quota-loading'), findsNothing);
        _expectRevealed(tester, _builtBox, 'after the credits arrived');
      });

      testWidgets('never pulls the list once the seller scrolled',
          (tester) async {
        final harness = await atTopWithPick(tester);
        harness.quotaGate = Completer<void>();
        await pickClip(tester);
        expect(_key('uploader-post-quota-loading'), findsOneWidget);
        await tester.drag(uploaderMainScroll, const Offset(0, -24));
        await tester.pump(const Duration(milliseconds: 500));
        final offset = _listOffset(tester);

        harness.quotaGate!.complete();
        await tester.pumpAndSettle();
        expect(_listOffset(tester), offset);
        expect(_fullyInList(tester, _builtBox), isFalse);
      });

      // The notice names the box below it; the box's reveal would pull the
      // notice the seller was just shown out of view.
      testWidgets('leaves a notice at the top in view when Next is refused',
          (tester) async {
        final harness = await atTopWithPick(tester);
        harness.quotaGate = Completer<void>();
        await pickClip(tester);
        expect(_key('uploader-post-quota-loading'), findsOneWidget);
        await tester.tap(_key('uploader-wizard-next'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(_notice, findsOneWidget);

        harness.quotaGate!.complete();
        await tester.pumpAndSettle();
        expect(_listOffset(tester), 0);
        expect(_notice, findsOneWidget);
      });
    });

    testWidgets(
        'sent to the clip step by the review check, the notice at the top '
        'stays in view', (tester) async {
      final harness = await _harness(tester);
      await tester.binding.setSurfaceSize(_shortPhone);
      await harness.seed();
      // The draft opens on the channels step, so the clip step has not shown
      // this clip's box yet when review sends the seller there.
      await harness.mount(tester);
      expect(_key('uploader-step-platforms'), findsOneWidget);
      await tester.tap(_key('uploader-progress-3'));
      await tester.pumpAndSettle();
      expect(_key('uploader-step-video'), findsOneWidget);
      expect(_notice, findsOneWidget);
      expect(_listOffset(tester), 0);
      expect(_fullyInList(tester, _builtBox), isFalse,
          reason: 'the box stays where the notice points: below');
    });

    testWidgets('split is drawn disabled with a note after a send began',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(uploaded: true);
      await harness.openClipStep(tester);
      await _reveal(tester, _box);
      // Trimming is locked once a file may have been uploaded.
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      expect(
          tester.widget<InkWell>(_key('uploader-clip-split-open')).onTap, isNull);
      expect(_key('uploader-long-clip-split-recovery'), findsOneWidget);
      await tester.tap(_key('uploader-clip-split-open'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(ClipSplitScreen), findsNothing);
    });
  });

  group('the first-time guide', () {
    late _MemoryGuideStore guides;

    setUp(() => guides = _MemoryGuideStore());

    Future<_Harness> guided(WidgetTester tester) async =>
        (await _harness(tester))..guideStore = guides;

    // A restored draft opens on the channels step, where the guide never
    // shows; once on the clip step its barrier would swallow a tap on the
    // progress control, so nothing is tapped there before the guide.
    Future<void> openOnClipStep(WidgetTester tester, _Harness harness) async {
      await harness.mount(tester);
      expect(_key('uploader-step-platforms'), findsOneWidget);
      expect(_guide, findsNothing);
      await goToUploaderStep(tester, 0);
      await tester.pumpAndSettle();
    }

    testWidgets('appears for a long clip and Got it closes it for good',
        (tester) async {
      final harness = await guided(tester);
      await harness.seed();
      await openOnClipStep(tester, harness);

      expect(_guide, findsOneWidget);
      expect(_key('long-clip-guide-bubble'), findsOneWidget);
      expect(_key('long-clip-guide-actions'), findsOneWidget);
      // The copy sits exactly over the real box.
      expect(tester.getRect(_key('long-clip-guide-actions')),
          rectMoreOrLessEquals(tester.getRect(_box), epsilon: 0.5));
      expect(guides.marks, isEmpty);

      await tester.tap(_key('long-clip-guide-dismiss'));
      await tester.pumpAndSettle();
      expect(_guide, findsNothing);
      expect(guides.marks, [_owner]);
      expect(_key('video-trim-choice-sheet'), findsNothing);

      // A rebuild does not bring it back.
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      expect(_guide, findsNothing);
      expect(guides.marks, [_owner]);
      expect(_box, findsOneWidget);
    });

    // 2026-12-06 on a Pixel 8: the guide brought the box into view once,
    // then the post credits arrived and their strip, taller than the
    // "loading" line it replaced, pushed the box under the Back/Next bar.
    testWidgets('keeps the box fully in the list as the layout above grows',
        (tester) async {
      final harness = await guided(tester)..quotaGate = Completer<void>();
      await tester.binding.setSurfaceSize(_shortPhone);
      await harness.seed();
      await openOnClipStep(tester, harness);
      expect(_guide, findsOneWidget);
      expect(_key('uploader-post-quota-loading'), findsOneWidget);
      _expectRevealed(tester, _builtBox, 'while the credits load');

      harness.quotaGate!.complete();
      await tester.pumpAndSettle();
      expect(_key('uploader-post-quota-loading'), findsNothing);
      expect(_guide, findsOneWidget);
      _expectRevealed(tester, _builtBox, 'after the credits arrived');
      expect(tester.getRect(_key('long-clip-guide-actions')),
          rectMoreOrLessEquals(tester.getRect(_box), epsilon: 0.5));

      await tester.tap(_key('long-clip-guide-dismiss'));
      await tester.pumpAndSettle();
      expect(_guide, findsNothing);
      _expectRevealed(tester, _builtBox, 'after Got it');
    });

    // 2026-12-06: "ตัดเหลือช่วงเดียวที่ยาวพอดีกับ / ช่องทาง" left one word
    // alone on a phone 360 dp wide. No line of the guide may do that, in any
    // interface language.
    for (final locale in const ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']) {
      for (final width in const [360.0, 393.0]) {
        testWidgets('$locale guide leaves no word alone at $width dp',
            (tester) async {
          await tester.runAsync(loadOnboardingEnglishFonts);
          final harness = await guided(tester)
            ..locale = locale
            ..theme = AppTheme.light;
          await tester.binding.setSurfaceSize(Size(width, 1000));
          await harness.seed();
          await openOnClipStep(tester, harness);
          expect(_guide, findsOneWidget);
          final texts = find.descendant(
              of: _key('long-clip-guide-bubble'),
              matching: find.byType(PostDeeBalancedWrap));
          expect(texts, findsAtLeastNWidgets(3));
          for (final wrap in texts.evaluate().toList()) {
            final finder = find.byWidget(wrap.widget);
            expectNoShortLastLine(tester, finder,
                width: tester
                    .renderObject<RenderBox>(finder)
                    .constraints
                    .maxWidth);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('trim in the copy closes it and opens the trim sheet',
        (tester) async {
      final harness = await guided(tester);
      await harness.seed();
      await openOnClipStep(tester, harness);
      expect(_guide, findsOneWidget);
      await tester.tap(_key('long-clip-guide-trim'));
      await tester.pumpAndSettle();
      expect(_guide, findsNothing);
      expect(guides.marks, [_owner]);
      expect(_key('video-trim-choice-sheet'), findsOneWidget);
      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsOneWidget);
    });

    testWidgets('split in the copy closes it and opens the split screen',
        (tester) async {
      final harness = await guided(tester);
      await harness.seed();
      await openOnClipStep(tester, harness);
      expect(_guide, findsOneWidget);
      await tester.tap(_key('long-clip-guide-split'));
      await tester.pumpAndSettle();
      expect(_guide, findsNothing);
      expect(guides.marks, [_owner]);
      expect(find.byType(ClipSplitScreen), findsOneWidget);
    });

    testWidgets('not shown once seen', (tester) async {
      guides.seen.add(_owner);
      final harness = await guided(tester);
      await harness.seed();
      await openOnClipStep(tester, harness);
      expect(_box, findsOneWidget);
      expect(_guide, findsNothing);
    });

    testWidgets('not shown while no channel is connected', (tester) async {
      final harness = await guided(tester)..connected = const [];
      await harness.seed(platforms: const {});
      await openOnClipStep(tester, harness);
      await _reveal(tester, _box);
      expect(_guide, findsNothing);
      expect(guides.marks, isEmpty);
    });

    testWidgets('not shown when the clip fits every connected channel',
        (tester) async {
      final harness = await guided(tester)
        ..connected = const ['TIKTOK', 'INSTAGRAM_REELS'];
      await harness.seed(platforms: const {'TIKTOK'});
      await openOnClipStep(tester, harness);
      expect(_box, findsNothing);
      expect(_guide, findsNothing);
    });

    testWidgets('not shown on the other steps, only back on the clip step',
        (tester) async {
      guides.gate = Completer<void>();
      final harness = await guided(tester);
      await harness.seed();
      await harness.mount(tester);
      // The answer is still loading: nothing covers the clip step yet.
      await goToUploaderStep(tester, 0);
      expect(_guide, findsNothing);
      await goToUploaderStep(tester, 1);
      guides.gate!.complete();
      await tester.pumpAndSettle();
      for (final step in [1, 2]) {
        await goToUploaderStep(tester, step);
        await tester.pumpAndSettle();
        expect(_guide, findsNothing, reason: 'step $step');
      }
      await goToUploaderStep(tester, 0);
      await tester.pumpAndSettle();
      expect(_guide, findsOneWidget);
      expect(guides.marks, isEmpty);
    });
  });
}
