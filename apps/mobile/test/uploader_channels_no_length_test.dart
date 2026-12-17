import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_es.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_ja.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_pt.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/channel_ready_test_actions.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Owner decision 2026-12-07: the channels step is only about choosing
// channels and their settings. A clip that is too long (or too short) for a
// channel is the clip step's business (its long-clip box and length card);
// no channel row warns about length or offers to trim, and every row ticks
// both ways.

const _owner = 'no-length-seller';
const _revision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _all = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
  'THREADS',
];

class _PresetApi implements ChannelPresetApi {
  _PresetApi([this.presets = const []]);

  List<ChannelPresetResult> presets;

  @override
  Future<ChannelPresetListResult> list() async =>
      ChannelPresetListResult(presets: presets, limit: 3);

  @override
  Future<ChannelPresetResult> create(
          {required String name,
          required List<ChannelPresetChannel> channels}) async =>
      throw StateError('No preset is saved in these tests');

  @override
  Future<ChannelPresetResult> update(String presetId,
          {required String name,
          required List<ChannelPresetChannel> channels}) async =>
      throw StateError('No preset is changed in these tests');

  @override
  Future<void> delete(String presetId) async =>
      throw StateError('No preset is deleted in these tests');
}

class _Fixture {
  _Fixture({this.duration = 200, this.tikTokDirect = false}) {
    directory = Directory.systemTemp.createTempSync('uploader-no-length-');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    video = picked('seller.mp4');
  }

  /// The clip's length in seconds.
  final double duration;

  /// TikTok can Direct Post (its connection carries an id and revision).
  final bool tikTokDirect;

  /// The TikTok account's Direct Post limit, read when asked.
  int tikTokLimit = 600;

  late final Directory directory;
  late final PickedVideoFile video;
  final drafts = TestPublishDraftStore(ownerUserId: _owner);
  final picks = <PickedVideoFile>[];
  final effects = <String>[];
  _PresetApi presets = _PresetApi();

  PickedVideoFile picked(String name) {
    final file = File('${directory.path}${Platform.pathSeparator}$name')
      ..writeAsBytesSync([1, 2, 3]);
    return PickedVideoFile(
      name: name,
      path: file.path,
      sizeBytes: file.lengthSync(),
      width: 720,
      height: 1280,
      durationSeconds: duration,
    );
  }

  TikTokPublishingOptionsResult _tikTokOptions() =>
      TikTokPublishingOptionsResult(
        connectionId: 'local-tiktok',
        creatorInfoRevision: _revision,
        creatorInfo: TikTokCreatorInfo(
          creatorAvatarUrl: '',
          creatorUsername: 'seller',
          creatorNickname: 'ร้าน TikTok',
          privacyLevelOptions: const [
            TikTokPrivacyLevel.publicToEveryone,
            TikTokPrivacyLevel.selfOnly,
          ],
          commentDisabled: false,
          duetDisabled: false,
          stitchDisabled: false,
          maxVideoPostDurationSec: tikTokLimit,
        ),
      );

  /// Seeds a draft that sends TikTok as a Direct Post and chooses
  /// [platforms].
  void seedDraft({Set<String> platforms = const {}, bool direct = true}) {
    final now = DateTime(2026, 12, 7, 10);
    drafts.drafts['draft'] = PublishDraft(
      version: publishDraftManifestVersion,
      id: 'draft',
      ownerUserId: _owner,
      submissionRequestId: 'submit_${'b' * 64}',
      createdAt: now,
      updatedAt: now,
      videoPath: video.path,
      videoName: video.name,
      videoSizeBytes: 3,
      videoWidth: 720,
      videoHeight: 1280,
      caption: 'คลิปสินค้า',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: platforms,
      platformSettings: PlatformPublishSettings(
        tiktokPublishMode:
            direct ? TikTokPublishMode.directPost : TikTokPublishMode.inboxDraft,
      ),
    );
  }

  Widget app({bool prefill = true, String? initialDraftId}) => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: drafts,
            initialDraftId: initialDraftId,
            enableRevenueCatBilling: false,
            channelPresetApi: presets,
            initialVideoPath:
                prefill && initialDraftId == null ? video.path : null,
            initialVideoName: video.name,
            initialVideoSizeBytes: 3,
            initialVideoWidth: 720,
            initialVideoHeight: 1280,
            initialVideoDurationSeconds:
                prefill && initialDraftId == null ? duration : null,
            readVideoMetadata: (path) async => VideoDimensions(
                width: 720, height: 1280, durationSeconds: duration),
            pickVideo: () async => picks.isEmpty ? null : picks.removeAt(0),
            loadSocialConnections: () async => [
              SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                directPostEnabled: tikTokDirect,
                connectionId: tikTokDirect ? 'local-tiktok' : null,
                connectionRevision: tikTokDirect ? _revision : null,
                externalAccountId: 'tiktok-seller',
                displayName: 'ร้าน TikTok',
              ),
              for (final platform in _all.skip(1))
                SocialConnectionResult(
                  platform: platform,
                  connected: true,
                  externalAccountId: 'account-$platform',
                  displayName: 'ร้าน $platform',
                ),
            ],
            loadSocialPublishingReadiness: () async => [
              SocialPublishingConnectionReadiness(
                platform: 'TIKTOK',
                state: SocialPublishingState.connected,
                connectionId: tikTokDirect ? 'local-tiktok' : null,
                connectionRevision: tikTokDirect ? _revision : null,
              ),
              for (final platform in _all.skip(1))
                SocialPublishingConnectionReadiness(
                    platform: platform,
                    state: SocialPublishingState.connected),
            ],
            loadTikTokDurationOptions: () async => _tikTokOptions(),
            loadTikTokPublishingOptions: () async => _tikTokOptions(),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: _owner,
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canSchedule: true,
              canUseAiCaptions: false,
              canUseAnalytics: false,
            ),
            checkPublishingReadiness: () async {},
            probePublishMedia: (_) async {
              effects.add('probe');
              return PublishMediaMetadata(
                durationSeconds: duration,
                width: 720,
                height: 1280,
                sizeBytes: 3,
                hasVideo: true,
                hasAudio: true,
                videoCodec: 'h264',
                audioCodec: 'aac',
                fps: 30,
                sampleRate: 48000,
                channels: 2,
                container: 'mp4',
              );
            },
            createUpload: (_) async {
              effects.add('upload');
              throw StateError('No upload in these tests');
            },
            uploadVideoFile: (_, __) async => effects.add('file'),
            createPost: (_) async {
              effects.add('post');
              throw StateError('No post in these tests');
            },
          ),
        ),
      );

  Future<void> mount(WidgetTester tester,
      {bool prefill = true, String? initialDraftId}) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(prefill: prefill, initialDraftId: initialDraftId));
    await tester.pumpAndSettle();
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _show(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 150, scrollable: uploaderMainScroll);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final target = _key(key);
  await _show(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Taps a control inside a sheet, scrolling it into view.
Future<void> _tapIn(WidgetTester tester, String key) async {
  final finder = _key(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _selected(String platform) => find
    .descendant(
      of: _key('uploader-platform-$platform'),
      matching: find.byIcon(Icons.check_circle_rounded),
    )
    .evaluate()
    .isNotEmpty;

bool _onStep(int step) =>
    _key('uploader-step-body-$step').evaluate().isNotEmpty;

/// A Text's words without the joiners that keep them on one line.
String _plain(WidgetTester tester, Finder text) => tester
    .widget<Text>(text)
    .data!
    .replaceAll('⁠', '')
    .replaceAll(' ', ' ');

String _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((widget) => widget.data)
    .whereType<String>()
    .join(' | ');

/// The length card on the clip step has [platform]'s row in red: the clip
/// really is too long (or too short) for it, so the rows checked on the
/// channels step are not plain because the clip happens to fit.
Future<void> _expectCardFlags(
    WidgetTester tester, String platform, Pattern status) async {
  await goToUploaderStep(tester, 0);
  final row = _key('video-duration-$platform');
  await _show(tester, row);
  expect(find.descendant(of: row, matching: find.textContaining(status)),
      findsOneWidget,
      reason: _texts(tester));
}

/// [platform]'s channels row shows nothing about the clip's length.
void _expectNoLengthState(String platform) {
  final row = _key('uploader-platform-$platform');
  expect(row, findsOneWidget);
  for (final key in [
    'uploader-platform-duration-$platform',
    'uploader-platform-trim-hint-$platform',
    'uploader-platform-trim-$platform',
    'uploader-platform-trim-edit-$platform',
  ]) {
    expect(_key(key), findsNothing, reason: key);
  }
  for (final icon in [Icons.content_cut_rounded, Icons.block_rounded]) {
    expect(find.descendant(of: row, matching: find.byIcon(icon)), findsNothing,
        reason: '$icon on $platform');
  }
  expect(
      find.descendant(
          of: row, matching: find.textContaining('โพสต์ช่องทางนี้ไม่ได้')),
      findsNothing);
  expect(find.descendant(of: row, matching: find.textContaining('ต้องใช้คลิป')),
      findsNothing);
}

/// On the channels step, [platform]'s row looks like any other: a tap ticks
/// it, a second tap unticks it, and no trim sheet ever opens.
Future<void> _expectPlainRowBothWays(
    WidgetTester tester, String platform) async {
  await goToUploaderStep(tester, 2);
  final row = _key('uploader-platform-$platform');
  await _show(tester, row);
  expect(_selected(platform), isFalse);
  _expectNoLengthState(platform);
  expect(tester.widget<InkWell>(row).onTap, isNotNull);

  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(_key('video-trim-choice-sheet'), findsNothing);
  expect(_selected(platform), isTrue, reason: _texts(tester));
  _expectNoLengthState(platform);
  // A Direct Post TikTok asks who can view when chosen (owner decision
  // 2026-12-17); closed unanswered here, as it is not about length.
  await closeTikTokAudienceQuestion(tester);

  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(_key('video-trim-choice-sheet'), findsNothing);
  expect(_selected(platform), isFalse);
  _expectNoLengthState(platform);
}

/// With the chosen channels on the channels step: Next lands on the clip
/// step, whose Next stays there naming the problem; the header's review
/// step from the channels step lands on the clip step too. Nothing is
/// uploaded or posted and review never shows.
Future<void> _expectHeldOnClipStep(
    WidgetTester tester, _Fixture fixture, Pattern message) async {
  expect(_onStep(2), isTrue);
  await _tap(tester, 'uploader-wizard-next');
  await answerChannelSettingsSheets(tester);
  expect(_onStep(0), isTrue, reason: _texts(tester));
  await _tap(tester, 'uploader-wizard-next');
  expect(_onStep(0), isTrue, reason: _texts(tester));
  expect(_onStep(1), isFalse);
  expect(_onStep(3), isFalse);
  expect(find.textContaining(message), findsOneWidget, reason: _texts(tester));

  await goToUploaderStep(tester, 2);
  await _tap(tester, 'uploader-progress-3');
  expect(_onStep(0), isTrue, reason: _texts(tester));
  expect(_onStep(3), isFalse);
  expect(find.textContaining(message), findsOneWidget, reason: _texts(tester));
  expect(_key('publish-review-confirm'), findsNothing);
  expect(fixture.effects.where((effect) => effect != 'probe'), isEmpty);
}

/// Ticks [platform] on the channels step.
Future<void> _tick(WidgetTester tester, String platform) async {
  await goToUploaderStep(tester, 2);
  await _tap(tester, 'uploader-platform-$platform');
  expect(_selected(platform), isTrue);
}

void main() {
  late AuthSession previous;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: _owner, idToken: 'no-length-token'));
  });

  tearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));

  group('a channel the clip does not fit is a plain row', () {
    // (row, clip length, what the length card says, the clip step's message)
    for (final (platform, duration, status, problem) in const [
      ('TIKTOK', 601.0, 'ยาวเกินไป', 'TikTok ต้องใช้คลิปยาวไม่เกิน 10 นาที'),
      (
        'YOUTUBE_SHORTS',
        181.0,
        'ยาวเกินไป',
        'YouTube Shorts ต้องใช้คลิปยาวไม่เกิน 3 นาที'
      ),
      (
        'INSTAGRAM_REELS',
        901.0,
        'ยาวเกินไป',
        'Instagram Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 15 นาที'
      ),
      (
        'FACEBOOK_REELS',
        91.0,
        'ยาวเกินไป',
        'Facebook Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 1 นาที 30 วินาที'
      ),
      ('THREADS', 301.0, 'ยาวเกินไป', 'Threads ต้องใช้คลิปยาวไม่เกิน 5 นาที'),
      (
        'INSTAGRAM_REELS',
        2.0,
        'ต้องยาวอย่างน้อย',
        'Instagram Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 15 นาที'
      ),
      (
        'FACEBOOK_REELS',
        2.0,
        'ต้องยาวอย่างน้อย',
        'Facebook Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 1 นาที 30 วินาที'
      ),
    ]) {
      testWidgets('$platform with a ${duration.toInt()} s clip', (tester) async {
        final fixture = _Fixture(duration: duration);
        await fixture.mount(tester);
        await _expectCardFlags(tester, platform, status);
        await _expectPlainRowBothWays(tester, platform);
        await _tick(tester, platform);
        await _expectHeldOnClipStep(
            tester, fixture, RegExp('$problem.*หรือเลือกคลิปใหม่'));
      });
    }

    testWidgets('TikTok Direct Post past the account limit', (tester) async {
      final fixture = _Fixture(duration: 120, tikTokDirect: true)
        ..tikTokLimit = 60
        ..seedDraft();
      await fixture.mount(tester, initialDraftId: 'draft');
      await _expectCardFlags(tester, 'TIKTOK', 'ยาวเกินไป');
      await _expectPlainRowBothWays(tester, 'TIKTOK');
      await _tick(tester, 'TIKTOK');
      // Ticked again, TikTok asks who can view once more; answered, TikTok
      // is set up, and the account's limit still holds on the clip step.
      await answerTikTokAudienceQuestion(tester, 'SELF_ONLY');
      await _expectHeldOnClipStep(tester, fixture,
          RegExp('TikTok ต้องใช้คลิปยาวไม่เกิน 1 นาที.*หรือเลือกคลิปใหม่'));
    });
  });

  group('no way past the clip step with a channel it does not fit', () {
    testWidgets('a channel ticked after the clip was chosen', (tester) async {
      final fixture = _Fixture();
      fixture.picks.add(fixture.picked('picked.mp4'));
      await fixture.mount(tester, prefill: false);
      await goToUploaderStep(tester, 0);
      await _tap(tester, 'uploader-video-preview-picker');
      expect(find.text('picked.mp4'), findsWidgets);
      await _tick(tester, 'FACEBOOK_REELS');
      await _expectHeldOnClipStep(
          tester, fixture, 'ด้านล่าง หรือเลือกคลิปใหม่');
    });

    testWidgets('select all chooses every connected channel', (tester) async {
      final fixture = _Fixture();
      await fixture.mount(tester);
      await goToUploaderStep(tester, 2);
      final selectAll = _key('uploader-select-all-platforms');
      await _show(tester, selectAll);
      expect(
          find.descendant(of: selectAll, matching: find.text('เลือกทั้งหมด')),
          findsOneWidget);
      expect(find.text('เลือกทั้งหมดที่รับคลิปนี้ได้'), findsNothing);
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      for (final platform in _all) {
        await _show(tester, _key('uploader-platform-$platform'));
        expect(_selected(platform), isTrue, reason: platform);
        _expectNoLengthState(platform);
      }
      expect(_key('video-trim-choice-sheet'), findsNothing);
      await _show(tester, selectAll);
      expect(
          find.descendant(of: selectAll, matching: find.text('เลือกทั้งหมด')),
          findsOneWidget);
      await _expectHeldOnClipStep(
          tester, fixture, 'ด้านล่าง หรือเลือกคลิปใหม่');
    });

    testWidgets('a saved channel set keeps its over-length channel',
        (tester) async {
      final fixture = _Fixture()
        ..presets = _PresetApi([
          const ChannelPresetResult(id: 'fb', name: 'เพจร้าน', channels: [
            ChannelPresetChannel(
                platform: 'FACEBOOK_REELS',
                settings: {'mode': 'publish', 'isAiGenerated': false}),
            ChannelPresetChannel(
                platform: 'INSTAGRAM_REELS',
                settings: {'shareToFeed': true, 'isAiGenerated': false}),
          ]),
        ]);
      await fixture.mount(tester);
      await goToUploaderStep(tester, 2);
      await _tap(tester, 'uploader-channel-preset-fb');
      expect(_selected('FACEBOOK_REELS'), isTrue);
      expect(_selected('INSTAGRAM_REELS'), isTrue);
      _expectNoLengthState('FACEBOOK_REELS');
      final notice = _key('uploader-channel-preset-notice');
      expect(notice, findsOneWidget);
      expect(
          find.descendant(
              of: notice, matching: find.text('ใช้ชุดช่องทาง “เพจร้าน” แล้ว')),
          findsOneWidget);
      expect(find.textContaining('คลิปยาวเกิน'), findsNothing);
      await _expectHeldOnClipStep(
          tester, fixture, 'ด้านล่าง หรือเลือกคลิปใหม่');
    });
  });

  testWidgets(
      'a channel trimmed on the clip step: no trim line on its row, its part '
      'kept through untick and tick, and the clip step lets it through',
      (tester) async {
    final fixture = _Fixture();
    await fixture.mount(tester);
    await _tick(tester, 'FACEBOOK_REELS');
    await _tap(tester, 'uploader-wizard-next');
    await answerChannelSettingsSheets(tester);
    expect(_onStep(0), isTrue, reason: _texts(tester));
    await _tap(tester, 'video-duration-trim-to-fit');
    expect(_key('video-trim-choice-sheet'), findsOneWidget);
    await _tapIn(tester, 'video-trim-choice-automatic');
    expect(_onStep(0), isTrue);
    final part = _key('video-duration-part-FACEBOOK_REELS');
    await _show(tester, part);
    expect(_plain(tester, part), 'ส่งช่วง 0:00.0–1:29.5');

    await goToUploaderStep(tester, 2);
    final row = _key('uploader-platform-FACEBOOK_REELS');
    await _show(tester, row);
    expect(_selected('FACEBOOK_REELS'), isTrue);
    _expectNoLengthState('FACEBOOK_REELS');
    // Untick and tick again: the part chosen on the clip step stays.
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(_selected('FACEBOOK_REELS'), isFalse);
    _expectNoLengthState('FACEBOOK_REELS');
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(_key('video-trim-choice-sheet'), findsNothing);
    expect(_selected('FACEBOOK_REELS'), isTrue);
    _expectNoLengthState('FACEBOOK_REELS');

    await goToUploaderStep(tester, 0);
    await _show(tester, part);
    expect(_plain(tester, part), 'ส่งช่วง 0:00.0–1:29.5');
    await _tap(tester, 'uploader-wizard-next');
    expect(_onStep(1), isTrue, reason: _texts(tester));
    expect(fixture.effects.where((effect) => effect != 'probe'), isEmpty);
  });

  testWidgets(
      'review: a length problem that appears there sends the seller to the '
      'clip step, whose Next returns to review', (tester) async {
    final fixture = _Fixture(duration: 252, tikTokDirect: true)
      ..seedDraft(platforms: const {'TIKTOK'}, direct: false);
    await fixture.mount(tester, initialDraftId: 'draft');
    // TikTok as a Direct Post with fresh choices: the draft saved as a
    // TikTok draft goes out directly now that TikTok can (owner decision
    // 2026-12-15).
    await goToUploaderStep(tester, 2);
    expect(_selected('TIKTOK'), isTrue);
    await _tap(tester, 'uploader-platform-settings-TIKTOK');
    await _tapIn(tester, 'uploader-tiktok-privacy');
    await tester.tap(find.text('เฉพาะฉัน').last);
    await tester.pumpAndSettle();
    await _tapIn(tester, 'uploader-tiktok-music-consent');
    await _tapIn(tester, 'uploader-platform-settings-save');
    await goToUploaderStep(tester, 3);
    expect(_onStep(3), isTrue, reason: _texts(tester));
    expect(_key('uploader-selected-duration-error'), findsNothing);

    // The account's limit is read again while the seller is on review and
    // now is shorter than the clip.
    fixture.tikTokLimit = 180;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(_onStep(3), isTrue);
    final notice = _key('uploader-selected-duration-error');
    await _show(tester, notice);
    expect(
        find.descendant(
            of: notice,
            matching: find.textContaining(
                'TikTok ต้องใช้คลิปยาวไม่เกิน 3 นาที กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่')),
        findsOneWidget);
    expect(find.descendant(of: notice, matching: find.text('แก้ช่องทาง')),
        findsNothing);
    final action = find.descendant(of: notice, matching: find.text('แก้คลิป'));
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();

    // The clip step, with its own message naming the long-clip box.
    expect(_onStep(0), isTrue, reason: _texts(tester));
    expect(
        find.textContaining(RegExp(
            'TikTok ต้องใช้คลิปยาวไม่เกิน 3 นาที.*ด้านล่าง หรือเลือกคลิปใหม่')),
        findsOneWidget,
        reason: _texts(tester));
    expect(_key('publish-review-confirm'), findsNothing);

    // Once the clip fits again, the clip step's Next goes straight back to
    // the review check, not on to the caption.
    fixture.tikTokLimit = 600;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await _tap(tester, 'uploader-wizard-next');
    expect(_onStep(3), isTrue, reason: _texts(tester));
    expect(_key('uploader-selected-duration-error'), findsNothing);
    expect(fixture.effects.where((effect) => effect != 'probe'), isEmpty);
  });

  test('the channels-step length and trim copy is gone from every catalog',
      () {
    const removed = [
      'Tap to trim to fit',
      'Video too long: {platforms}',
      'Edit channels',
    ];
    for (final key in removed) {
      expect(postDeeUiTranslations.containsKey(key), isFalse, reason: key);
      expect(japaneseUiTranslations.containsKey(key), isFalse, reason: key);
      expect(spanishUiTranslations.containsKey(key), isFalse, reason: key);
      expect(portugueseUiTranslations.containsKey(key), isFalse, reason: key);
    }
    // The review action that replaced "Edit channels" is translated.
    expect(postDeeUiTranslations.containsKey('Edit clip'), isTrue);
    expect(japaneseUiTranslations.containsKey('Edit clip'), isTrue);
    expect(spanishUiTranslations.containsKey('Edit clip'), isTrue);
    expect(portugueseUiTranslations.containsKey('Edit clip'), isTrue);
  });
}
