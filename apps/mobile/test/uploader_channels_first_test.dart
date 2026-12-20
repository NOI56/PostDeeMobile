import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_defaults_store.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_step_order.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/channel_ready_test_actions.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_channels_english_test.dart' show ChannelsEnglishFixture;
import 'uploader_video_english_test.dart';

// Step identities; the header draws them channels, clip, caption, review.
const _clip = 0;
const _caption = 1;
const _channels = 2;
const _review = 3;
const _order = [_channels, _clip, _caption, _review];

const _labels = {
  _channels: 'ขั้นตอนที่ 1 จาก 4 · เลือกช่องทาง',
  _clip: 'ขั้นตอนที่ 2 จาก 4 · เลือกคลิป',
  _caption: 'ขั้นตอนที่ 3 จาก 4 · เขียนแคปชั่น',
  _review: 'ขั้นตอนที่ 4 จาก 4 · ตรวจทาน',
};
const _stepKeys = {
  _clip: 'uploader-step-video',
  _caption: 'uploader-step-caption',
  _channels: 'uploader-step-platforms',
  _review: 'uploader-step-review',
};

class _Wizard {
  _Wizard(this.root);

  final Directory root;
  late File video = File('${root.path}/seller.mp4')
    ..writeAsBytesSync(List<int>.filled(64, 1));

  /// Connected channels, as API values.
  List<String> connected = const ['TIKTOK'];
  bool identities = true;
  double duration = 10;
  String locale = 'th';
  var apiWrites = 0;

  /// TikTok can Direct Post and its accounts carry ids, so this device's
  /// remembered channel settings apply; see [_signedInWizard].
  bool tikTokDirect = false;
  SubscriptionStatusResult subscription = _pro;

  /// The account posts only publicly (a paid plan's TikTok), so choosing
  /// TikTok asks nothing; otherwise the seller picks from [tikTokPrivacy].
  bool tikTokPublicOnly = false;
  List<TikTokPrivacyLevel> tikTokPrivacy = const [TikTokPrivacyLevel.selfOnly];
  var tikTokOptionReads = 0;

  /// The next read of TikTok's options finds Direct Post closed, and the
  /// connections read after it say so.
  bool tikTokDirectClosesOnRead = false;
  final defaults = _DefaultsStore();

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
            fullScreen: true,
            draftStore: TestPublishDraftStore(),
            enableRevenueCatBilling: false,
            probePublishMedia: _probe,
            readVideoMetadata: (path) async => VideoDimensions(
                width: 1080, height: 1920, durationSeconds: duration),
            platformPublishDefaultsStore: defaults,
            loadSubscription: tikTokDirect ? () async => subscription : null,
            loadSocialConnections: () async => [
              for (final platform in connected)
                SocialConnectionResult(
                    platform: platform,
                    connected: true,
                    directPostEnabled: tikTokDirect,
                    directPostPublicOnly: tikTokPublicOnly,
                    connectionId: tikTokDirect ? 'local-$platform' : null,
                    connectionRevision: tikTokDirect ? _revision : null,
                    displayName: identities ? 'Shop $platform' : null,
                    externalAccountId:
                        identities ? 'account-$platform' : null),
            ],
            loadSocialPublishingReadiness: () async => [
              for (final platform in connected)
                SocialPublishingConnectionReadiness(
                    platform: platform,
                    state: SocialPublishingState.connected,
                    connectionId: tikTokDirect ? 'local-$platform' : null,
                    connectionRevision: tikTokDirect ? _revision : null),
            ],
            loadTikTokPublishingOptions: tikTokDirect
                ? () async {
                    tikTokOptionReads++;
                    if (tikTokDirectClosesOnRead) {
                      tikTokDirect = false;
                      throw const ApiException('Direct Post is closed',
                          statusCode: 409, code: tikTokDirectPostDisabledCode);
                    }
                    return TikTokPublishingOptionsResult(
                        connectionId: 'local-TIKTOK',
                        creatorInfoRevision: _revision,
                        creatorInfo: TikTokCreatorInfo(
                            creatorAvatarUrl: '',
                            creatorUsername: 'seller',
                            creatorNickname: 'Shop TIKTOK',
                            privacyLevelOptions: tikTokPrivacy,
                            commentDisabled: false,
                            duetDisabled: false,
                            stitchDisabled: false,
                            maxVideoPostDurationSec: 600));
                  }
                : null,
            loadTikTokDurationOptions: () async =>
                throw const ApiException('unavailable'),
            pickVideo: () async => PickedVideoFile(
                name: 'seller.mp4',
                path: video.path,
                sizeBytes: video.lengthSync(),
                width: 1080,
                height: 1920,
                durationSeconds: duration),
            checkPublishingReadiness: () async {
              apiWrites++;
              throw StateError('Navigation must not prepare publishing');
            },
            createUpload: (_) async {
              apiWrites++;
              throw StateError('Navigation must not upload');
            },
            createPost: (_) async {
              apiWrites++;
              throw StateError('Navigation must not publish');
            },
          ),
        ),
      );

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

const _revision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _basic = SubscriptionStatusResult(
  userId: 'test-user',
  plan: 'BASIC',
  status: 'ACTIVE',
  phoneVerified: true,
  requiresPhoneVerification: false,
  canSchedule: false,
  canUseAiCaptions: true,
  canUseAnalytics: false,
);
const _pro = SubscriptionStatusResult(
  userId: 'test-user',
  plan: 'PRO',
  status: 'ACTIVE',
  phoneVerified: true,
  requiresPhoneVerification: false,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: true,
);

/// This device's remembered channel settings.
class _DefaultsStore implements PlatformPublishDefaultsStore {
  PlatformPublishDefaults? value;
  Object? loadError;
  var loads = 0;

  @override
  Future<PlatformPublishDefaults?> load(
      PlatformPublishDefaultsScope scope) async {
    loads++;
    if (loadError case final error?) throw error;
    return value?.platform.apiValue == scope.platform.apiValue ? value : null;
  }

  @override
  Future<void> save(PlatformPublishDefaultsScope scope,
      PlatformPublishDefaults defaults,
      {bool Function()? isCurrent}) async {}

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {}
}

/// A signed-in seller whose TikTok can Direct Post and whose device
/// remembers TikTok's Direct Post mode.
Future<_Wizard> _signedInWizard(WidgetTester tester) async {
  final previous = PostDeeAuthSessionStore.instance.session;
  PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
      userId: 'test-user', idToken: 'channels-first-token'));
  addTearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));
  return (await _wizard(tester))
    ..tikTokDirect = true
    ..defaults.value = PlatformPublishDefaults.fromSettings(
        SocialPlatform.tiktok,
        const PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.directPost));
}

Future<_Wizard> _wizard(WidgetTester tester) async {
  final root = Directory.systemTemp.createTempSync('channels-first-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Wizard(root);
}

Finder _key(String key) => find.byKey(ValueKey(key));

void _expectOnStep(int step) {
  for (final entry in _stepKeys.entries) {
    expect(_key(entry.value), entry.key == step ? findsOneWidget : findsNothing,
        reason: 'step ${entry.key}');
  }
}

void _expectNextLabel(String label) => expect(
    find.descendant(
        of: _key('uploader-wizard-next'), matching: find.text(label)),
    findsOneWidget);

void _expectCompleted(Set<int> steps) {
  for (final step in _order) {
    expect(_key('uploader-progress-complete-$step'),
        steps.contains(step) ? findsOneWidget : findsNothing,
        reason: 'step $step');
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 180,
        scrollable: uploaderMainScroll);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String platform) async {
  final channel = _key('uploader-platform-$platform');
  await _scrollTo(tester, channel);
  await tester.tap(channel);
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester) async {
  final picker = _key('uploader-video-preview-picker');
  await _scrollTo(tester, picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
}

Future<void> _write(WidgetTester tester, String caption) async {
  final field = _key('uploader-caption-field');
  await _scrollTo(tester, field);
  await tester.enterText(field, caption);
  await tester.pump();
}

Future<void> _next(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.tap(_key('uploader-wizard-next'));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(_key('uploader-wizard-back'));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = _key(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

final _settingsSheet = _key('uploader-platform-settings-sheet');

/// Chooses who can view in TikTok's open settings; the test account offers
/// only "only me".
Future<void> _chooseOnlyMe(WidgetTester tester) async {
  await _tapKey(tester, 'uploader-tiktok-privacy');
  await tester.tap(find.text('เฉพาะฉัน').last);
  await tester.pumpAndSettle();
}

/// TikTok's settings opened on the channels step for Direct Post: who can
/// view and TikTok's music agreement are both given there (owner decision
/// 2026-12-16), and Save waits for the agreement.
Future<void> _answerTikTokBeforeClip(WidgetTester tester) async {
  expect(_settingsSheet, findsOneWidget);
  expect(_key('uploader-tiktok-agreements-at-review'), findsNothing);
  await _chooseOnlyMe(tester);
  await _tapKey(tester, 'uploader-platform-settings-save');
  expect(_settingsSheet, findsOneWidget);
  await _tapKey(tester, 'uploader-tiktok-music-consent');
  await _tapKey(tester, 'uploader-platform-settings-save');
  expect(_settingsSheet, findsNothing);
}

/// Chooses TikTok on the test account, whose one audience is "only me":
/// the question opens when TikTok is chosen and closes on the answer
/// (owner decision 2026-12-17).
Future<void> _chooseTikTokOnlyMe(WidgetTester tester) async {
  await _select(tester, 'TIKTOK');
  expect(tikTokAudienceQuestion, findsOneWidget);
  await answerTikTokAudienceQuestion(tester, 'SELF_ONLY');
  expect(tikTokAudienceQuestion, findsNothing);
}

/// Taps a step in the header without asserting where the seller lands.
Future<void> _tapProgress(WidgetTester tester, int step) async {
  await tester.pump();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final progress = _key('uploader-progress-$step');
  await tester.ensureVisible(progress);
  await tester.pump();
  await tester.tap(progress);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // flutter_test_config.dart lets other tests skip the channels step;
    // these test the rule itself.
    final skippable = debugUploaderChannelsSkippable;
    debugUploaderChannelsSkippable = false;
    addTearDown(() => debugUploaderChannelsSkippable = skippable);
    // These tests also test the toast a chosen channel shows.
    final toasts = debugChannelReadyToasts;
    debugChannelReadyToasts = true;
    addTearDown(() => debugChannelReadyToasts = toasts);
  });

  group('the header', () {
    testWidgets('draws channels, clip, caption, review with their places',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final wizard = await _wizard(tester);
        await wizard.mount(tester);
        final centers = [
          for (final step in _order)
            tester.getCenter(_key('uploader-progress-$step')).dx,
        ];
        for (var index = 1; index < centers.length; index++) {
          expect(centers[index], greaterThan(centers[index - 1]));
        }
        for (final (place, step) in _order.indexed) {
          expect(
              find.descendant(
                  of: _key('uploader-progress-circle-$step'),
                  matching: find.text('${place + 1}')),
              findsOneWidget,
              reason: 'step $step');
          final node = tester.getSemantics(_key('uploader-progress-$step'));
          expect(node.label, _labels[step]);
          expect(node, isSemantics(isSelected: step == _channels));
        }
        expect(
            find.descendant(
                of: _key('uploader-progress-$_channels'),
                matching: find.text('ช่องทาง')),
            findsOneWidget);

        // Each line belongs to the step it leaves: channels → clip →
        // caption → review. Review leaves nothing.
        for (final (from, to) in const [
          (_channels, _clip),
          (_clip, _caption),
          (_caption, _review),
        ]) {
          final line = tester.getRect(_key('uploader-progress-connector-$from'));
          expect(line.left,
              closeTo(tester.getRect(_key('uploader-progress-circle-$from')).right, 0.5));
          expect(line.right,
              closeTo(tester.getRect(_key('uploader-progress-circle-$to')).left, 0.5));
        }
        expect(_key('uploader-progress-connector-$_review'), findsNothing);
        expect(wizard.apiWrites, 0);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('a step shows complete only once the seller is past it',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      _expectCompleted({});
      await _select(tester, 'TIKTOK');
      _expectCompleted({});
      await _next(tester);
      _expectOnStep(_clip);
      _expectCompleted({_channels});
      expect(
          tester
              .widget<FractionallySizedBox>(
                  _key('uploader-progress-connector-fill-$_channels'))
              .widthFactor,
          1);
      await _pick(tester);
      await _next(tester);
      _expectOnStep(_caption);
      _expectCompleted({_channels, _clip});

      // Back on the first step nothing before it can be complete.
      await goToUploaderStep(tester, _channels);
      _expectCompleted({});
      expect(wizard.apiWrites, 0);
    });

    testWidgets('channels stay complete while the clip is too long',
        (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['FACEBOOK_REELS']
        ..duration = 252;
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      // Facebook asks nothing on the way out of the channels.
      await _next(tester);
      await _pick(tester);
      _expectOnStep(_clip);
      // The clip is too long for Facebook: not the channels step's check.
      _expectCompleted({_channels});
    });

    testWidgets(
        'the clip step has no check mark while a chosen channel finds the '
        'clip too long', (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS']
        ..duration = 252;
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      await _next(tester);
      await _pick(tester);
      // The header moves freely; only the clip step's own Next refuses.
      await _tapProgress(tester, _caption);
      _expectOnStep(_caption);
      _expectCompleted({_channels});
      expect(
          tester
              .widget<FractionallySizedBox>(
                  _key('uploader-progress-connector-fill-$_clip'))
              .widthFactor,
          0);

      // Without the channel that finds it too long, the clip is ready.
      await goToUploaderStep(tester, _channels);
      await _select(tester, 'FACEBOOK_REELS');
      await _select(tester, 'TIKTOK');
      await _tapProgress(tester, _caption);
      _expectOnStep(_caption);
      _expectCompleted({_channels, _clip});
    });

    testWidgets(
        'the channels cannot be skipped: the header keeps the seller there '
        'until a channel is chosen', (tester) async {
      const message = 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน';
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      for (final step in [_clip, _caption, _review]) {
        await _tapProgress(tester, step);
        _expectOnStep(_channels);
        expect(find.text(message), findsOneWidget, reason: 'step $step');
        _expectCompleted({});
      }
      await _select(tester, 'TIKTOK');
      expect(find.text(message), findsNothing);
      await _tapProgress(tester, _caption);
      _expectOnStep(_caption);
      _expectCompleted({_channels});
      expect(wizard.apiWrites, 0);
    });

    testWidgets('the header does not skip a channel with an unknown account',
        (tester) async {
      final wizard = await _wizard(tester)..identities = false;
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _tapProgress(tester, _clip);
      _expectOnStep(_channels);
      expect(find.textContaining('ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน'),
          findsOneWidget);
      _expectCompleted({});
    });

    testWidgets(
        'the header leaves the channels as Next does: remembered settings '
        'first, and a failed read stays there', (tester) async {
      const failed =
          'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน';
      final wizard = await _signedInWizard(tester);
      wizard.defaults.loadError = StateError('storage');
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      // Who can view is left unanswered, so the header has it to ask.
      await closeTikTokAudienceQuestion(tester);
      await waitForChannelReadyToast(tester);
      await _tapProgress(tester, _caption);
      _expectOnStep(_channels);
      expect(find.text(failed), findsOneWidget);

      wizard.defaults.loadError = null;
      await _tapProgress(tester, _caption);
      // The remembered Direct Post applied on the way out, and who can view
      // is asked before the seller leaves.
      _expectOnStep(_channels);
      await _answerTikTokBeforeClip(tester);
      _expectOnStep(_caption);
      // Read when TikTok was chosen, then by each header tap.
      expect(wizard.defaults.loads, 3);
      await goToUploaderStep(tester, _channels);
      expect(find.text('โพสต์ตรง · เฉพาะฉัน'), findsOneWidget);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'removing every channel later locks the steps after the channels '
        'again', (tester) async {
      const message = 'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน';
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'มีแคปชั่นแล้ว');
      await goToUploaderStep(tester, _channels);
      await _select(tester, 'TIKTOK');
      for (final step in [_clip, _caption, _review]) {
        await _tapProgress(tester, step);
        _expectOnStep(_channels);
        expect(find.text(message), findsOneWidget, reason: 'step $step');
      }
      await _next(tester);
      _expectOnStep(_channels);
      expect(find.text(message), findsOneWidget);
      expect(wizard.apiWrites, 0);
    });

    for (final (locale, label, next) in const [
      ('en', 'Step 1 of 4 · Choose channels', 'Next: Video'),
      ('ja', null, '次へ：動画'),
      ('vi', null, 'Tiếp: Video'),
      ('tl', null, 'Susunod: Video'),
      ('es', null, 'Siguiente: Video'),
      ('pt', null, 'Avançar: Vídeo'),
    ]) {
      testWidgets('$locale: the first step and its Next are translated',
          (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final wizard = await _wizard(tester)..locale = locale;
          await wizard.mount(tester);
          _expectOnStep(_channels);
          _expectNextLabel(next);
          if (label != null) {
            expect(
                tester.getSemantics(_key('uploader-progress-$_channels')).label,
                label);
          }
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      });
    }
  });

  group('moving through the steps', () {
    testWidgets('a new post opens on channels with no Back button',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      _expectOnStep(_channels);
      expect(_key('uploader-wizard-back'), findsNothing);
      _expectNextLabel('ถัดไป: เลือกคลิป');
    });

    testWidgets('Next names the next step and Back returns in order',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      _expectOnStep(_clip);
      _expectNextLabel('ถัดไป: เขียนแคปชั่น');
      expect(_key('uploader-wizard-back'), findsOneWidget);
      await _pick(tester);
      await _next(tester);
      _expectOnStep(_caption);
      _expectNextLabel('ถัดไป: ตรวจทาน');
      await _write(tester, 'แคปชั่นตามลำดับใหม่');
      await _next(tester);
      _expectOnStep(_review);
      expect(_key('publish-review-confirm'), findsOneWidget);

      await _back(tester);
      _expectOnStep(_caption);
      expect(find.text('แคปชั่นตามลำดับใหม่'), findsOneWidget);
      await _back(tester);
      _expectOnStep(_clip);
      expect(find.text('seller.mp4'), findsOneWidget);
      await _back(tester);
      _expectOnStep(_channels);
      expect(_key('uploader-wizard-back'), findsNothing);
      expect(
          find.descendant(
              of: _key('uploader-platform-TIKTOK'),
              matching: find.byIcon(Icons.check_circle_rounded)),
          findsOneWidget);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('system back walks back and asks to leave on channels',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      _expectOnStep(_clip);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      _expectOnStep(_channels);
      expect(_key('uploader-exit-dialog'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_key('uploader-exit-dialog'), findsOneWidget);
    });
  });

  group('what each Next checks', () {
    testWidgets('channels: something must be selected', (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _next(tester);
      _expectOnStep(_channels);
      expect(find.text('เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน'), findsOneWidget);
    });

    testWidgets('channels: ticking a channel clears that message',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _next(tester);
      expect(find.text('เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน'), findsOneWidget);
      await _select(tester, 'TIKTOK');
      _expectOnStep(_channels);
      expect(find.text('เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน'), findsNothing);
      await _next(tester);
      _expectOnStep(_clip);
    });

    testWidgets('channels: choosing TikTok leaves other channels tappable '
        'without preselecting an audience', (tester) async {
      final wizard = await _signedInWizard(tester)
        ..subscription = _basic
        ..connected = const ['TIKTOK', 'YOUTUBE_SHORTS']
        ..tikTokPrivacy = const [
          TikTokPrivacyLevel.publicToEveryone,
          TikTokPrivacyLevel.selfOnly,
        ];
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      final channel = tester.element(_key('uploader-platform-TIKTOK'));
      expect(ModalRoute.of(channel)!.isCurrent, isTrue);
      expect(tikTokAudienceQuestion, findsOneWidget);
      expect(_settingsSheet, findsNothing);
      expect(find.text('โพสต์ตรง · ทุกคน'), findsNothing);
      expect(channelReadyToast, findsNothing);
      final oldTap = tester
          .widget<OutlinedButton>(_key('tiktok-quick-audience-PUBLIC_TO_EVERYONE'))
          .onPressed!;
      await _select(tester, 'YOUTUBE_SHORTS');
      expect(find.text('ตั้งค่า YouTube ให้แล้ว'), findsOneWidget);
      await waitForChannelReadyToast(tester);
      await _select(tester, 'TIKTOK');
      expect(tikTokAudienceQuestion, findsNothing);
      // A late tap from the previous selection cannot set a new audience.
      await _select(tester, 'TIKTOK');
      oldTap();
      await tester.pumpAndSettle();
      expect(tikTokAudienceQuestion, findsOneWidget);
      expect(find.text('โพสต์ตรง · ทุกคน'), findsNothing);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('channels: Next reveals the unanswered inline audience '
        'without opening settings or choosing for the seller', (tester) async {
      final wizard = await _signedInWizard(tester)..subscription = _basic;
      await tester.binding.setSurfaceSize(const Size(360, 720));
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      // Revealing the question scrolls the step header off a small screen.
      _expectNextLabel('ถัดไป: เลือกคลิป');
      expect(_settingsSheet, findsNothing);
      expect(_key('tiktok-quick-audience-SELF_ONLY').hitTestable(),
          findsOneWidget);
      expect(channelReadyToast, findsNothing);
      await answerTikTokAudienceQuestion(tester, 'SELF_ONLY');
      await _next(tester);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: TikTok asks only who can view when chosen, then Next goes '
        'straight to the clip', (tester) async {
      final wizard = await _signedInWizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      // Owner decision 2026-12-17: the question opens when TikTok is chosen,
      // with TikTok's music declaration and nothing picked in advance; no
      // settings sheet, and no draft to choose (owner decision 2026-12-15).
      expect(tikTokAudienceQuestion, findsOneWidget);
      expect(_settingsSheet, findsNothing);
      expect(_key('tiktok-quick-audience-music-line'), findsOneWidget);
      expect(find.text('Shop TIKTOK'), findsWidgets);
      expect(_key('uploader-tiktok-mode-inbox'), findsNothing);
      await answerTikTokAudienceQuestion(tester, 'SELF_ONLY');
      expect(tikTokAudienceQuestion, findsNothing);
      expect(channelReadyToast, findsOneWidget);
      expect(find.text('ตั้งค่า TikTok ให้แล้ว'), findsOneWidget);
      expect(wizard.defaults.loads, 1);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      // The channel row shows the remembered Direct Post and the choice.
      await _back(tester);
      expect(find.text('โพสต์ตรง · เฉพาะฉัน'), findsOneWidget);
      expect(find.text('ร่างใน TikTok'), findsNothing);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: a remembered TikTok draft posts directly once TikTok can',
        (tester) async {
      final wizard = await _signedInWizard(tester);
      // Remembered before 2026-12-15, when drafts could still be chosen.
      wizard.defaults.value = PlatformPublishDefaults.fromSettings(
          SocialPlatform.tiktok,
          const PlatformPublishSettings(
              tiktokPublishMode: TikTokPublishMode.inboxDraft));
      await wizard.mount(tester);
      await _chooseTikTokOnlyMe(tester);
      expect(find.text('ร่างใน TikTok'), findsNothing);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      await _back(tester);
      expect(find.text('โพสต์ตรง · เฉพาะฉัน'), findsOneWidget);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: Direct Post found closed when TikTok is chosen sends the '
        'draft and asks nothing', (tester) async {
      final wizard = await _signedInWizard(tester);
      await wizard.mount(tester);
      wizard.tikTokDirectClosesOnRead = true;
      await _select(tester, 'TIKTOK');
      expect(wizard.tikTokOptionReads, 1);
      expect(tikTokAudienceQuestion, findsNothing);
      // The connections were read again and TikTok sends its draft.
      expect(find.text('ร่างใน TikTok'), findsOneWidget);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('channels: TikTok sends a draft only while it cannot post',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      expect(find.text('ร่างใน TikTok'), findsOneWidget);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
    });

    testWidgets(
        'channels: TikTok\'s question closed unanswered leaves Next to open '
        'its settings, which stay on the channels until saved', (tester) async {
      final wizard = await _signedInWizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await closeTikTokAudienceQuestion(tester);
      expect(channelReadyToast, findsNothing);
      expect(find.text('ต้องตั้งค่าโพสต์ตรง'), findsOneWidget);
      await _next(tester);
      expect(_settingsSheet, findsOneWidget);
      // Save waits for who can view.
      await _tapKey(tester, 'uploader-platform-settings-save');
      expect(_settingsSheet, findsOneWidget);
      await _tapKey(tester, 'uploader-platform-settings-cancel');
      _expectOnStep(_channels);
      expect(_key('uploader-platform-validation-TIKTOK'), findsOneWidget);
      expect(find.text('ต้องตั้งค่าโพสต์ตรง'), findsOneWidget);
      _expectNextLabel('ถัดไป: เลือกคลิป');
      // Next asks again.
      await _next(tester);
      await _answerTikTokBeforeClip(tester);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('channels: a failed read of remembered settings stays there',
        (tester) async {
      const failed =
          'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน';
      final wizard = await _signedInWizard(tester);
      wizard.defaults.loadError = StateError('storage');
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await closeTikTokAudienceQuestion(tester);
      await _next(tester);
      _expectOnStep(_channels);
      expect(find.text(failed), findsOneWidget);
      // Not a problem with the channel choice, so changing it keeps it.
      await _select(tester, 'TIKTOK');
      expect(find.text(failed), findsOneWidget);
    });

    testWidgets('channels: a channel needs a known account', (tester) async {
      final wizard = await _wizard(tester)..identities = false;
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      _expectOnStep(_channels);
      expect(find.textContaining('ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน'),
          findsOneWidget);
    });

    testWidgets(
        'channels: Facebook has nothing to answer and publishes on the Page',
        (tester) async {
      final wizard = await _wizard(tester)..connected = const ['FACEBOOK_REELS'];
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      // No "too long" marks or trim rows: the channels step never shows
      // them (owner decision 2026-12-07).
      expect(_key('uploader-platform-duration-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-trim-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-trim-hint-FACEBOOK_REELS'), findsNothing);
      expect(find.text('เผยแพร่บนเพจ'), findsOneWidget);
      expect(_key('uploader-platform-validation-FACEBOOK_REELS'), findsNothing);

      // Its settings say so, with no Page draft to choose.
      await _tapKey(tester, 'uploader-platform-settings-FACEBOOK_REELS');
      expect(_key('uploader-facebook-publish-now'), findsOneWidget);
      expect(_key('uploader-facebook-publish'), findsNothing);
      expect(_key('uploader-facebook-page-draft'), findsNothing);
      await _tapKey(tester, 'uploader-platform-settings-cancel');

      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: YouTube is set up when chosen, its toast opens the '
        'settings, the title comes from the caption', (tester) async {
      final wizard = await _wizard(tester)..connected = const ['YOUTUBE_SHORTS'];
      await wizard.mount(tester);
      await _select(tester, 'YOUTUBE_SHORTS');
      // Owner decision 2026-12-17: nothing opens; the toast says it is set
      // up, and the row is ready.
      expect(_settingsSheet, findsNothing);
      expect(find.text('ตั้งค่า YouTube ให้แล้ว'), findsOneWidget);
      expect(find.text('ต้องตั้งค่า'), findsNothing);
      expect(find.text('สาธารณะ'), findsOneWidget);
      // "แก้ไข" opens YouTube's settings with both answers given as "no".
      await tester.tap(find.text('แก้ไข'));
      await tester.pumpAndSettle();
      expect(_settingsSheet, findsOneWidget);
      // No caption yet: the title will follow it.
      expect(tester.widget<Text>(_key('uploader-youtube-title-preview')).data,
          'ใช้ชื่อจากแคปชั่น');
      // Always public (owner decision 2026-12-15): nothing to choose.
      expect(_key('uploader-youtube-visibility'), findsNothing);
      expect(_key('uploader-youtube-visibility-public'), findsOneWidget);
      await _tapKey(tester, 'uploader-platform-settings-cancel');
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'ตั้งค่า YouTube ตอนเลือก');
      await _next(tester);
      _expectOnStep(_review);
      expect(find.text('สำหรับเด็ก: ไม่ใช่'), findsOneWidget);
      expect(find.text('ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: ไม่มี'),
          findsOneWidget);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('channels: the set-up toast leaves by itself', (tester) async {
      final wizard = await _wizard(tester)..connected = const ['FACEBOOK_REELS'];
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      expect(find.text('ตั้งค่า Facebook ให้แล้ว'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2500));
      expect(channelReadyToast, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(channelReadyToast, findsNothing);
      _expectOnStep(_channels);
    });

    testWidgets(
        'channels: a paid TikTok that posts only publicly asks nothing when '
        'chosen', (tester) async {
      final wizard = await _signedInWizard(tester)
        ..tikTokPublicOnly = true
        ..tikTokPrivacy = const [
          TikTokPrivacyLevel.publicToEveryone,
          TikTokPrivacyLevel.selfOnly,
        ];
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      expect(tikTokAudienceQuestion, findsNothing);
      expect(_settingsSheet, findsNothing);
      expect(find.text('ตั้งค่า TikTok ให้แล้ว'), findsOneWidget);
      expect(find.text('โพสต์ตรง · ทุกคน'), findsOneWidget);
      // TikTok's account details are read once, when TikTok is chosen.
      expect(wizard.tikTokOptionReads, 1);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'TikTok สาธารณะ');
      await _next(tester);
      _expectOnStep(_review);
      // TikTok's music declaration is shown before posting.
      expect(find.text('เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok'),
          findsOneWidget);
      expect(find.text('ความคิดเห็น: ปิด, Duet: ปิด, Stitch: ปิด'),
          findsOneWidget);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: choosing every channel at once sets them up with one toast',
        (tester) async {
      final wizard = await _signedInWizard(tester)
        ..connected = const ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS']
        ..tikTokPublicOnly = true
        ..tikTokPrivacy = const [TikTokPrivacyLevel.publicToEveryone];
      await wizard.mount(tester);
      await _tapKey(tester, 'uploader-select-all-platforms');
      expect(_settingsSheet, findsNothing);
      expect(
          find.text('ตั้งค่าช่องทางที่เลือกให้แล้ว แก้ได้ที่ “ตั้งค่าช่องทาง”'),
          findsOneWidget);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: Instagram and Threads have nothing that must be answered',
        (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['INSTAGRAM_REELS', 'THREADS'];
      await wizard.mount(tester);
      await _select(tester, 'INSTAGRAM_REELS');
      await _select(tester, 'THREADS');
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: TikTok, YouTube and Facebook chosen one by one are each set '
        'up, and only TikTok asks who can view', (tester) async {
      final wizard = await _signedInWizard(tester)
        ..connected = const ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'];
      await wizard.mount(tester);
      await _chooseTikTokOnlyMe(tester);
      await waitForChannelReadyToast(tester);
      await _select(tester, 'YOUTUBE_SHORTS');
      expect(find.text('ตั้งค่า YouTube ให้แล้ว'), findsOneWidget);
      await waitForChannelReadyToast(tester);
      await _select(tester, 'FACEBOOK_REELS');
      expect(find.text('ตั้งค่า Facebook ให้แล้ว'), findsOneWidget);
      expect(_settingsSheet, findsNothing);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'channels: answers given before the clip leave review nothing to ask',
        (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['FACEBOOK_REELS', 'YOUTUBE_SHORTS'];
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      await waitForChannelReadyToast(tester);
      await _select(tester, 'YOUTUBE_SHORTS');
      // Nothing asks: both are set up when chosen.
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'ตั้งค่าครบตั้งแต่ช่องทาง');
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_review);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('clip: a clip must be chosen', (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      await _next(tester);
      _expectOnStep(_clip);
      expect(find.text('เลือกวิดีโอจากเครื่องก่อน'), findsOneWidget);
    });

    testWidgets('clip: too long for a chosen channel stays on the clip',
        (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS']
        ..duration = 252;
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      await _next(tester);
      await _pick(tester);
      await _next(tester);
      _expectOnStep(_clip);
      // The long-clip box on this step is the way out, and the message
      // names its tiles.
      expect(_key('uploader-long-clip-actions'), findsOneWidget);
      expect(_key('video-duration-trim-to-fit'), findsOneWidget);
      expect(_key('uploader-clip-split-prompt'), findsOneWidget);
      expect(
          find.textContaining('ถึง 1 นาที 30 วินาที เลือก “ตัดคลิปให้พอดี” '
              'หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่'),
          findsOneWidget);
      expect(find.textContaining('กรุณายกเลิกช่องทางนี้'), findsNothing);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('clip: a clip that fits goes on to the caption',
        (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['TIKTOK', 'FACEBOOK_REELS'];
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      await _next(tester);
      await _pick(tester);
      await _next(tester);
      _expectOnStep(_caption);
    });

    testWidgets('caption: a caption is needed before review', (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      await _pick(tester);
      await _next(tester);
      await _next(tester);
      _expectOnStep(_caption);
      expect(_key('uploader-caption-required-notice'), findsOneWidget);
      expect(_key('publish-review-confirm'), findsNothing);
    });
  });

  group('the review gate', () {
    testWidgets('no channel: review stays on channels with its message',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _tapProgress(tester, _review);
      _expectOnStep(_channels);
      expect(find.text('เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน'), findsOneWidget);
      _expectCompleted({});
      expect(wizard.apiWrites, 0);
    });

    testWidgets('no clip: tapping review lands on the clip', (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _tapProgress(tester, _review);
      _expectOnStep(_clip);
      expect(find.text('เลือกวิดีโอจากเครื่องก่อน'), findsOneWidget);
      _expectCompleted({_channels});
      // The clip comes after the channels the seller was on: Next goes on
      // as usual.
      _expectNextLabel('ถัดไป: เขียนแคปชั่น');
    });

    testWidgets('sent back to the clip, Next returns to the review check',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await goToUploaderStep(tester, _caption);
      await _write(tester, 'แคปชั่นก่อนคลิป');
      await _next(tester);
      _expectOnStep(_clip);
      expect(find.text('เลือกวิดีโอจากเครื่องก่อน'), findsOneWidget);
      _expectNextLabel('ถัดไป: ตรวจทาน');
      // The clip's own check still comes first.
      await _next(tester);
      _expectOnStep(_clip);
      _expectNextLabel('ถัดไป: ตรวจทาน');
      await _pick(tester);
      await _next(tester);
      _expectOnStep(_review);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('leaving that step forgets the way back to review',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await goToUploaderStep(tester, _caption);
      await _write(tester, 'แคปชั่นก่อนคลิป');
      await _next(tester);
      _expectOnStep(_clip);
      _expectNextLabel('ถัดไป: ตรวจทาน');
      await _back(tester);
      _expectOnStep(_channels);
      await _next(tester);
      _expectOnStep(_clip);
      _expectNextLabel('ถัดไป: เขียนแคปชั่น');
      await _pick(tester);
      await _next(tester);
      _expectOnStep(_caption);
    });

    testWidgets('no caption: tapping review lands on the caption',
        (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await goToUploaderStep(tester, _clip);
      await _pick(tester);
      await goToUploaderStep(tester, _channels);
      await _tapProgress(tester, _review);
      _expectOnStep(_caption);
      expect(_key('uploader-caption-required-notice'), findsOneWidget);
      expect(_key('publish-review-confirm'), findsNothing);
    });

    testWidgets('a clip too long for a chosen channel goes back to the clip',
        (tester) async {
      final wizard = await _wizard(tester)
        ..connected = const ['FACEBOOK_REELS']
        ..duration = 252;
      await wizard.mount(tester);
      await _select(tester, 'FACEBOOK_REELS');
      // Facebook asks nothing on the way out, by the header or by Next.
      await _tapProgress(tester, _clip);
      _expectOnStep(_clip);
      await _pick(tester);
      await goToUploaderStep(tester, _caption);
      await _write(tester, 'คลิปยาว');
      await _next(tester);
      _expectOnStep(_clip);
      // The message points at the long-clip box on this step.
      expect(_key('uploader-long-clip-actions'), findsOneWidget);
      expect(find.textContaining('ด้านล่าง หรือเลือกคลิปใหม่'), findsOneWidget);
      expect(find.textContaining('กรุณายกเลิกช่องทางนี้'), findsNothing);
      _expectNextLabel('ถัดไป: ตรวจทาน');
    });

    testWidgets(
        'TikTok Direct Post: every answer before the clip, so review asks '
        'nothing again', (tester) async {
      final wizard = await _signedInWizard(tester);
      await wizard.mount(tester);
      await _chooseTikTokOnlyMe(tester);
      await _next(tester);
      _expectOnStep(_clip);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'โพสต์ตรงลง TikTok');
      _expectNextLabel('ถัดไป: ตรวจทาน');
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_review);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'a different clip, a new caption and another channel keep TikTok\'s '
        'answers', (tester) async {
      final wizard = await _signedInWizard(tester)
        ..connected = const ['TIKTOK', 'INSTAGRAM_REELS'];
      await wizard.mount(tester);
      await _chooseTikTokOnlyMe(tester);
      await _next(tester);
      await _pick(tester);
      wizard.video = File('${wizard.root.path}/other.mp4')
        ..writeAsBytesSync(List<int>.filled(64, 2));
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'อีกคลิปหนึ่ง');
      await _write(tester, 'อีกคลิปหนึ่ง แก้แคปชั่นแล้ว');
      // Another channel added later asks nothing of TikTok.
      await _tapProgress(tester, _channels);
      await _select(tester, 'INSTAGRAM_REELS');
      expect(_key('uploader-platform-validation-TIKTOK'), findsNothing);
      await _tapProgress(tester, _review);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_review);
      expect(wizard.apiWrites, 0);
    });

    testWidgets(
        'TikTok settings opened again and closed unsaved keep the answers',
        (tester) async {
      final wizard = await _signedInWizard(tester);
      await wizard.mount(tester);
      await _chooseTikTokOnlyMe(tester);
      await waitForChannelReadyToast(tester);
      await _next(tester);
      await _back(tester);
      _expectOnStep(_channels);
      await _tapKey(tester, 'uploader-platform-settings-TIKTOK');
      expect(_settingsSheet, findsOneWidget);
      // What was agreed is still ticked.
      expect(
          tester
              .widget<CheckboxListTile>(_key('uploader-tiktok-music-consent'))
              .value,
          isTrue);
      await _tapKey(tester, 'uploader-platform-settings-cancel');
      expect(_key('uploader-platform-validation-TIKTOK'), findsNothing);
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_clip);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'เปิดตั้งค่าดูอีกครั้ง');
      await _next(tester);
      expect(_settingsSheet, findsNothing);
      _expectOnStep(_review);
      expect(wizard.apiWrites, 0);
    });

    testWidgets('everything ready: caption Next opens review', (tester) async {
      final wizard = await _wizard(tester);
      await wizard.mount(tester);
      await _select(tester, 'TIKTOK');
      await _next(tester);
      await _pick(tester);
      await _next(tester);
      await _write(tester, 'พร้อมตรวจทาน');
      await _next(tester);
      _expectOnStep(_review);
      _expectCompleted({_channels, _clip, _caption});
      expect(wizard.apiWrites, 0);
    });
  });

  group('a resumed draft', () {
    const missing = 'ไม่พบวิดีโอของฉบับร่างนี้ในเครื่อง';
    const videoName = 'ร่างที่เปิดต่อ.mp4';
    Finder body(int step) => _key('uploader-step-body-$step');

    testWidgets('opens on channels when its clip is there', (tester) async {
      final (fixture, _) = await _seedDraft(tester, videoName);
      await fixture.mount(tester);
      expect(body(_channels), findsOneWidget);
      expect(find.text(missing), findsNothing);
      expect(fixture.apiWrites, 0);
    });

    testWidgets('opens on the clip step with the error when its clip is gone',
        (tester) async {
      final (fixture, draft) = await _seedDraft(tester, videoName);
      File(draft.videoPath).deleteSync();
      await fixture.mount(tester);
      expect(body(_clip), findsOneWidget);
      expect(find.text(missing), findsOneWidget);
      expect(find.text(videoName), findsNothing);
      expect(_key('uploader-video-preview-open'), findsNothing);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a draft still opening ends the same way when its clip is gone',
        (tester) async {
      final (fixture, draft) = await _seedDraft(tester, videoName);
      final load = Completer<PublishDraft?>();
      fixture.store.loadGate = load.future;
      addTearDown(() {
        if (!load.isCompleted) load.complete(null);
      });
      await fixture.mount(tester);
      expect(find.text('กำลังเปิดฉบับร่าง...'), findsOneWidget);
      File(draft.videoPath).deleteSync();
      load.complete(draft);
      await tester.pumpAndSettle();
      expect(body(_clip), findsOneWidget);
      expect(find.text(missing), findsOneWidget);
      expect(find.text(videoName), findsNothing);
      expect(fixture.apiWrites, 0);
    });
  });

  group('a clip set', () {
    testWidgets('lands on the caption and Back walks the order',
        (tester) async {
      await _mountSet(tester, VideoEnglishFixture(locale: const Locale('th')));

      // A set lands on the caption, as after a split.
      _expectOnStep(_caption);
      expect(
          tester.getCenter(_key('uploader-progress-$_channels')).dx,
          lessThan(tester.getCenter(_key('uploader-progress-$_clip')).dx));
      _expectNextLabel('ถัดไป: ตรวจทาน');

      // Back walks the order: the split parts, then the channels.
      await _back(tester);
      _expectOnStep(_clip);
      await _scrollTo(tester, _key('uploader-prepared-clips'));
      expect(_key('uploader-prepared-clips'), findsOneWidget);
      _expectNextLabel('ถัดไป: เขียนแคปชั่น');
      await _back(tester);
      _expectOnStep(_channels);
      expect(_key('uploader-wizard-back'), findsNothing);
      _expectNextLabel('ถัดไป: เลือกคลิป');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a channel no longer connected: caption Next lands on channels with '
        'its notice as the error', (tester) async {
      // Nothing is connected, so the set's Instagram Reels is not either.
      final fixture = VideoEnglishFixture(locale: const Locale('th'));
      await _mountSet(tester, fixture);
      _expectOnStep(_caption);

      await _next(tester);
      _expectOnStep(_channels);
      expect(_key('clip-group-review'), findsNothing);
      final notice = tester.widget<PostDeeNotice>(
          _key('uploader-draft-unavailable-notice'));
      expect(notice.message,
          'ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม: Instagram Reels '
          'เชื่อมต่อก่อน หรือเอาออกจากโพสต์นี้');
      expect(notice.icon, Icons.error_outline);
      // Named once: the notice, not the form's top box as well.
      expect(find.textContaining('ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม'),
          findsOneWidget);
      // The channels cannot be skipped: the header keeps the seller there
      // with the same notice until the channel is connected or removed.
      for (final step in [_clip, _caption]) {
        await _tapProgress(tester, step);
        _expectOnStep(_channels);
        expect(
            find.textContaining('ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม'),
            findsOneWidget,
            reason: 'step $step');
      }
      await _next(tester);
      _expectOnStep(_channels);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'chosen, connected channels are done even while a part still needs '
        'its channel settings', (tester) async {
      // Facebook has no Page choice yet, which only review asks for.
      final fixture = ChannelsEnglishFixture(locale: const Locale('th'))
        ..initialVideo = null;
      await _mountSet(tester, fixture, platform: 'FACEBOOK_REELS');
      _expectOnStep(_caption);
      expect(_key('uploader-progress-complete-$_channels'), findsOneWidget);
      // Back on the channels, the header goes on past them.
      await goToUploaderStep(tester, _channels);
      await _tapProgress(tester, _caption);
      _expectOnStep(_caption);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a post-text problem stays on the caption', (tester) async {
      final fixture = ChannelsEnglishFixture(locale: const Locale('th'))
        ..initialVideo = null;
      await _mountSet(tester, fixture);
      _expectOnStep(_caption);

      await _write(tester, 'x' * 2201);
      // The seller is scrolled down to the parts when they tap Next.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(uploaderMainScroll).position;
      expect(scroll.maxScrollExtent, greaterThan(0));
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pumpAndSettle();
      await _next(tester);
      _expectOnStep(_caption);
      expect(_key('clip-group-review'), findsNothing);
      // The message is brought back into view at the top of the step.
      expect(scroll.pixels, 0);
      expect(find.textContaining('2,200'), findsWidgets);
      expect(_key('uploader-draft-unavailable-notice'), findsNothing);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Saves a single-post TikTok draft for the signed-in seller, to be opened
/// as Create post opens a draft from Home.
Future<(VideoEnglishFixture, PublishDraft)> _seedDraft(
    WidgetTester tester, String videoName) async {
  SharedPreferences.setMockInitialValues({});
  PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: videoEnglishOwner, idToken: 'channels-first-draft-token'));
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  final fixture = VideoEnglishFixture(locale: const Locale('th'))
    ..initialDraftId = 'resume-draft';
  addTearDown(fixture.dispose);
  await tester.binding.setSurfaceSize(const Size(430, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final video = fixture.makeVideo(videoName);
  final now = DateTime.now().toUtc();
  final draft = await fixture.store.saveDraft(PublishDraftSaveRequest(
      id: 'resume-draft',
      createdAt: now,
      updatedAt: now,
      videoFile: File(video.path),
      videoName: video.name,
      videoSizeBytes: video.sizeBytes,
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'แคปชั่นร่าง',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {'TIKTOK'}));
  return (fixture, draft);
}

/// Saves a one-part clip set sent to [platform] (Instagram Reels unless
/// named) and opens it, the way Create post opens a set after a split.
Future<void> _mountSet(WidgetTester tester, VideoEnglishFixture fixture,
    {String platform = 'INSTAGRAM_REELS'}) async {
  SharedPreferences.setMockInitialValues({});
  PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: videoEnglishOwner, idToken: 'channels-first-set-token'));
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  fixture.initialDraftId = 'order-source';
  addTearDown(fixture.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.binding.setSurfaceSize(const Size(430, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final now = DateTime.now().toUtc();
  for (final id in ['order-source', 'order-part']) {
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
        caption: 'แคปชั่นของชุด',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: {platform},
        clipGroupId: 'order-group',
        isClipGroupSource: id == 'order-source'));
  }
  await fixture.store.saveClipGroup(
      ClipGroupDraft(
          id: 'order-group',
          ownerUserId: videoEnglishOwner,
          sourceDraftId: 'order-source',
          title: 'ชุดตามลำดับ',
          sharedCaption: 'แคปชั่นของชุด',
          deliveryMode: ClipGroupDeliveryMode.immediate,
          createdAt: now,
          updatedAt: now,
          items: [
            ClipGroupItem(
                draftId: 'order-part',
                index: 0,
                sourceStartSeconds: 0,
                sourceEndSeconds: 10,
                platformApiValues: {platform})
          ]),
      expectedRevision: null);
  await tester.pumpWidget(fixture.app());
  await tester.pumpAndSettle();
}
