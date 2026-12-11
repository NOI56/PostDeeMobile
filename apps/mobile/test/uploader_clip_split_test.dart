import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/features/captions/caption_writing_style_store.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_store.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_edit.dart';
import 'package:postdee_mobile/features/uploader/clip_split_progress_art.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';
import 'package:postdee_mobile/features/uploader/cover_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/drafts_grid_test_actions.dart';
import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_keep_post_test_actions.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart';

class _MemoryStyleStore implements CaptionWritingStyleStore {
  CaptionWritingStyleProfile profile = const CaptionWritingStyleProfile();

  @override
  Future<CaptionWritingStyleProfile> load(String ownerUserId,
          {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async =>
      profile;

  @override
  Future<void> save(String ownerUserId, CaptionWritingStyleProfile profile,
      {CaptionStyleSlot slot = CaptionStyleSlot.initial}) async {
    this.profile = profile;
  }

  @override
  Future<void> clear(String ownerUserId) async {
    profile = const CaptionWritingStyleProfile();
  }
}

class _Fixture extends VideoEnglishFixture {
  _Fixture({super.locale = const Locale('th')});

  var segmentCalls = 0;
  var cleanups = 0;

  /// The cut parts were made without the HDR-to-SDR colour conversion.
  bool cutsSkipToneMap = false;
  ClipSegmentRequest? lastRequest;
  Completer<ClipSegmentBatchResult>? segmentGate;
  final durations = <String, double>{};
  bool connected = false;
  final coverRequests = <CoverEditorRequest>[];
  CoverEditorResult? coverResult;
  DateTime? currentTime;
  CaptionWritingStyleStore styleStore =
      const SharedPreferencesCaptionWritingStyleStore();
  // Set only by tests that ask AI for a clip-set caption; AI media uploads
  // are then allowed, while splitting itself still must not upload.
  UploaderRealClipCaptionGenerator? generateCaption;
  // Counts the AI caption's local preparation (stills of the source clip).
  var frameExtractions = 0;

  /// The phone's clip editor, behind the scissors on each split part; off
  /// like on the web unless a test turns it on.
  bool clipEditor = false;
  UploaderClipEditorLauncher? openClipEditor;

  @override
  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await super.mount(tester, settle: settle);
  }

  /// A new post opens on the channels step; the split offer is on the clip
  /// step, reached from the header as the seller would.
  Future<void> mountOnClip(WidgetTester tester) async {
    await mount(tester);
    await goToUploaderStep(tester, 0);
  }

  @override
  UploaderScreen screen() => UploaderScreen(
        fullScreen: true,
        // No FFmpeg in widget tests: the split screen's stills stay plain.
        trimFrameSource: (_, __) async => null,
        draftStore: store,
        initialDraftId: initialDraftId,
        enableRevenueCatBilling: false,
        now: () => currentTime ?? DateTime.now(),
        initialVideoPath: initialVideo?.path,
        initialVideoName: initialVideo?.name,
        initialVideoSizeBytes: initialVideo?.sizeBytes,
        initialVideoWidth: initialVideo?.width,
        initialVideoHeight: initialVideo?.height,
        initialVideoDurationSeconds: initialVideo?.durationSeconds,
        readVideoMetadata: (path) async => VideoDimensions(
            width: 1080,
            height: 1920,
            durationSeconds: durations[path] ?? initialVideo?.durationSeconds),
        loadSubscription: () async => quota,
        loadPostQuota: () async => quota,
        loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120),
        ),
        loadSocialConnections: () async => connected
            ? [
                for (final p in [
                  'TIKTOK',
                  'YOUTUBE_SHORTS',
                  'INSTAGRAM_REELS',
                  'FACEBOOK_REELS'
                ])
                  SocialConnectionResult(
                      platform: p,
                      connected: true,
                      displayName: 'Test $p',
                      externalAccountId: 'account-$p',
                      connectionId: 'connection-$p',
                      connectionRevision: 'revision-$p'),
              ]
            : const [],
        loadSocialPublishingReadiness: () async => connected
            ? [
                for (final p in [
                  'TIKTOK',
                  'YOUTUBE_SHORTS',
                  'INSTAGRAM_REELS',
                  'FACEBOOK_REELS'
                ])
                  SocialPublishingConnectionReadiness(
                      platform: p,
                      state: SocialPublishingState.ready,
                      connectionId: 'connection-$p',
                      connectionRevision: 'revision-$p'),
              ]
            : const [],
        probePublishMedia: probeValidPublishMedia,
        openCoverEditor: (_, request) async {
          coverRequests.add(request);
          return coverResult;
        },
        segmentClip: (request) async {
          segmentCalls++;
          lastRequest = request;
          return segmentGate == null ? result(request) : segmentGate!.future;
        },
        captionWritingStyleStore: styleStore,
        enableClipEditor: clipEditor,
        openClipEditor: openClipEditor,
        // No FFmpeg in widget tests: the AI caption gets no stills.
        extractFrames: (_, {int maxFrames = 10}) async {
          frameExtractions++;
          return const [];
        },
        generateRealClipCaption: generateCaption,
        uploadVideoFile: generateCaption == null ? null : (_, __) async {},
        createUpload: (request) async {
          if (generateCaption != null) {
            return UploadResult(
                id: 'caption-upload',
                videoS3Key: 'uploads/$videoEnglishOwner/${request.fileName}',
                storageProvider: 's3');
          }
          apiWrites++;
          throw StateError('Splitting must not upload');
        },
        createPost: (_) async {
          apiWrites++;
          throw StateError('Splitting must not publish');
        },
      );

  ClipSegmentBatchResult result(ClipSegmentRequest request) {
    final outputs = <ClipSegmentResult>[];
    for (final range in request.ranges) {
      final video = makeVideo('part-${range.index}.mp4',
          duration: range.endSeconds - range.startSeconds);
      durations[video.path] = video.durationSeconds!;
      outputs.add(ClipSegmentResult(
          file: File(video.path),
          fileName: video.name,
          index: range.index,
          startSeconds: range.startSeconds,
          endSeconds: range.endSeconds,
          metadata: PublishMediaMetadata(
              durationSeconds: video.durationSeconds,
              width: 1080,
              height: 1920,
              sizeBytes: video.sizeBytes,
              hasVideo: true,
              hasAudio: true,
              videoCodec: 'h264',
              audioCodec: 'aac',
              fps: 30)));
    }
    return ClipSegmentBatchResult(
        parts: outputs,
        hdrToneMapSkipped: cutsSkipToneMap,
        // The in-memory draft fixture references these files. Native cleanup
        // is observed here; test-owned files are removed by makeVideo teardown.
        cleanup: () async => cleanups++);
  }
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  if (key == 'clip-split-confirm') {
    // The draft service checks real files; let those OS futures complete.
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
      if (i > 5 && _key('uploader-clip-split-progress').evaluate().isEmpty) {
        break;
      }
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the split tile in the long-clip box above the length card',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('en'));
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-prompt'));
    // In the box above the length card, as a tile rather than a filled
    // button.
    final guide = find.byKey(const ValueKey('video-duration-guide'));
    expect(
        find.ancestor(
            of: _key('uploader-clip-split-prompt'),
            matching: _key('uploader-long-clip-actions')),
        findsOneWidget);
    if (guide.evaluate().isNotEmpty) {
      expect(tester.getBottomLeft(_key('uploader-long-clip-actions')).dy,
          lessThan(tester.getTopLeft(guide).dy));
    }
    expect(
        find.descendant(
            of: _key('uploader-clip-split-prompt'),
            matching: find.byType(FilledButton)),
        findsNothing);
    expect(find.text('Split into parts'), findsOneWidget);
    expect(
        find.descendant(
            of: _key('uploader-clip-split-prompt'),
            matching: findDisplayText('Post the whole video')),
        findsOneWidget);
    expect(fixture.segmentCalls, 0);
    expect(fixture.store.savedRequests, isEmpty);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final before = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: videoEnglishOwner, idToken: 'clip-split-test'));
    addTearDown(
        () => before.isSignedIn ? sessions.signIn(before) : sessions.clear());
  });

  testWidgets(
      'only offers inline splitting after a measured clip exceeds a limit',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('short.mp4', duration: 30);
    await fixture.mountOnClip(tester);
    expect(_key('uploader-clip-split-open'), findsNothing);
    expect(fixture.segmentCalls, 0);
    expect(fixture.store.savedRequests, isEmpty);
  });

  testWidgets('reviewing then cancelling preserves the source without writes',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    expect(find.byType(ClipSplitScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(fixture.segmentCalls, 0);
    expect(fixture.store.savedRequests, isEmpty);
    expect(File(fixture.initialVideo!.path).existsSync(), isTrue);
    expect(find.byType(ClipSplitScreen), findsNothing);
    expect(_key('uploader-clip-split-open'), findsOneWidget);
  });

  testWidgets(
      'confirmed plan keeps independent requests together in one review group',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    final source = File(fixture.initialVideo!.path).readAsBytesSync();
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    await _tap(tester, 'clip-split-confirm');
    expect(fixture.segmentCalls, 1);
    expect(fixture.lastRequest!.ranges, hasLength(5));
    // Source and all six independent media drafts stay on the device, while
    // the seller sees one group rather than opening the first child alone.
    expect(fixture.store.drafts, hasLength(7));
    expect(
        fixture.store.drafts.values
            .skip(1)
            .map((d) => d.submissionRequestId)
            .toSet(),
        hasLength(6));
    expect(
        fixture.store.savedRequests.every((d) =>
            d.uploadedMedia == null &&
            d.scheduledAt == null &&
            d.coverDesign == null),
        isTrue);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(fixture.store.drafts.values.every((d) => d.clipGroupId != null),
        isTrue);
    expect(fixture.store.drafts.values.where((d) => d.isClipGroupSource),
        hasLength(1));
    expect(File(fixture.initialVideo!.path).readAsBytesSync(), source);
    expect(fixture.cleanups, 1);
    expect(fixture.apiWrites, 0);
  });

  for (final skipped in [false, true]) {
    testWidgets(
        'a split ${skipped ? 'made without' : 'made with'} the colour '
        'conversion ${skipped ? 'says so once it is ready' : 'adds no notice'}',
        (tester) async {
      final fixture = _Fixture()..cutsSkipToneMap = skipped;
      addTearDown(fixture.dispose);
      fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
      await fixture.mountOnClip(tester);
      await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
      await _tap(tester, 'uploader-clip-split-open');
      await _tap(tester, 'clip-split-confirm');

      expect(fixture.segmentCalls, 1);
      expect(_key('uploader-step-caption'), findsOneWidget);
      final notice = _key('uploader-clip-split-hdr-notice');
      expect(notice, skipped ? findsOneWidget : findsNothing);
      expect(
          find.text(
              'บางช่วงของคลิป HDR นี้ปรับสีไม่สำเร็จ อาจดูซีดกว่าคลิปต้นฉบับ'),
          skipped ? findsOneWidget : findsNothing);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cancelling preparation leaves no generated drafts',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    fixture.segmentGate = Completer<ClipSegmentBatchResult>();
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    await tester.ensureVisible(_key('clip-split-confirm'));
    await tester.tap(_key('clip-split-confirm'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.segmentCalls, 1);
    expect(find.text('กำลังเตรียมชุดคลิป'), findsOneWidget);
    expect(
        find.text(
            'เก็บต้นฉบับเป็นฉบับร่างแล้ว ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์'),
        findsOneWidget);
    await tester.tap(_key('uploader-clip-split-cancel'));
    await tester.pump();
    expect(fixture.lastRequest!.isCancelled!(), isTrue);
    fixture.segmentGate!.complete(fixture.result(fixture.lastRequest!));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(fixture.store.savedRequests, hasLength(1));
    expect(fixture.store.savedRequests.single.videoName, 'long.mp4');
    expect(fixture.cleanups, 1);
    expect(File(fixture.initialVideo!.path).existsSync(), isTrue);
  });

  Future<Completer<void>> openPreparationWhileSaving(
      WidgetTester tester, _Fixture fixture) async {
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    fixture.segmentGate = Completer<ClipSegmentBatchResult>();
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    // Saving the original copies the whole clip; on a phone that takes
    // seconds. Hold it so the test sees what the seller sees meanwhile.
    final saving = Completer<void>();
    fixture.store.saveGate = saving;
    await tester.ensureVisible(_key('clip-split-confirm'));
    await tester.tap(_key('clip-split-confirm'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.store.saveAttempts, 1);
    expect(fixture.segmentCalls, 0);
    return saving;
  }

  testWidgets(
      'the preparation picture opens at once, while the original is saved',
      (tester) async {
    // A seller waited on a grey "please wait" bar while the original was
    // copied and thought the app had frozen (owner report 2026-11-27).
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    final saving = await openPreparationWhileSaving(tester, fixture);
    final dialog = _key('uploader-clip-split-progress');
    expect(dialog, findsOneWidget);
    expect(find.text('กำลังเตรียมชุดคลิป'), findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.byType(ClipSplitProgressArt)),
        findsOneWidget);
    expect(find.text('กำลังเตรียมตัดคลิป...'), findsOneWidget);
    // The original is not saved yet, so the note must not say it is.
    expect(
        find.text(
            'กำลังเก็บต้นฉบับเป็นฉบับร่าง ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์'),
        findsOneWidget);
    expect(
        find.text(
            'เก็บต้นฉบับเป็นฉบับร่างแล้ว ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์'),
        findsNothing);
    // No measurable steps yet, so the bar moves on its own.
    expect(
        tester
            .widget<LinearProgressIndicator>(find.descendant(
                of: dialog, matching: find.byType(LinearProgressIndicator)))
            .value,
        isNull);

    fixture.store.saveGate = null;
    saving.complete();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.segmentCalls, 1);
    expect(find.text('กำลังตัดตอนที่ 1 จาก 5 · 0%'), findsOneWidget);
    expect(
        find.text(
            'เก็บต้นฉบับเป็นฉบับร่างแล้ว ยังไม่อัปโหลด ไม่โพสต์ และไม่ใช้เครดิตโพสต์'),
        findsOneWidget);
    fixture.segmentGate!.complete(fixture.result(fixture.lastRequest!));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
      if (dialog.evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(fixture.apiWrites, 0);
  });

  testWidgets('stopping while the original is saved never starts cutting',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    final awake = <bool>[];
    final previousAwake = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.setter = (keepOn) async => awake.add(keepOn);
    addTearDown(() => PostDeeScreenAwake.setter = previousAwake);
    final saving = await openPreparationWhileSaving(tester, fixture);
    await tester.tap(_key('uploader-clip-split-cancel'));
    await tester.pump();
    expect(find.text('กำลังหยุด...'), findsOneWidget);

    fixture.store.saveGate = null;
    saving.complete();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(fixture.segmentCalls, 0);
    expect(_key('uploader-clip-split-progress'), findsNothing);
    expect(find.text('หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง'),
        findsOneWidget);
    expect(fixture.store.savedRequests, hasLength(1));
    expect(fixture.store.savedRequests.single.videoName, 'long.mp4');
    expect(awake, [true, false]);
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stop while the original is still being saved leaves at once',
      (tester) async {
    // A friend's phone kept "กำลังหยุด..." for close to a minute while an
    // 11-15 minute original was copied and hashed (2026-12-07).
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.store.gateHonoursCancel = true;
    final awake = <bool>[];
    final previousAwake = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.setter = (keepOn) async => awake.add(keepOn);
    addTearDown(() => PostDeeScreenAwake.setter = previousAwake);
    await openPreparationWhileSaving(tester, fixture);
    await tester.tap(_key('uploader-clip-split-cancel'));
    // The save stays held: only Stop may end it.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(_key('uploader-clip-split-progress'), findsNothing);
    expect(find.text('หยุดเตรียมคลิปแล้ว คลิปยังอยู่ในโพสต์นี้'),
        findsOneWidget);
    expect(find.text('หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง'),
        findsNothing);
    expect(fixture.store.savedRequests, isEmpty);
    expect(fixture.segmentCalls, 0);
    expect(awake, [true, false]);
    // The clip is still the post's clip, and the form can move on.
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(_key('uploader-clip-split-open'), findsOneWidget);
    expect(File(fixture.initialVideo!.path).existsSync(), isTrue);
    expect(
        tester
            .widget<OutlinedButton>(_key('uploader-wizard-back'))
            .onPressed,
        isNotNull);
    expect(
        tester.widget<FilledButton>(_key('uploader-wizard-next')).onPressed,
        isNotNull);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preparation counts cut parts and shows each part percent',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    fixture.segmentGate = Completer<ClipSegmentBatchResult>();
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    await tester.ensureVisible(_key('clip-split-confirm'));
    await tester.tap(_key('clip-split-confirm'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Six drafts, but only five parts are cut; the full-length one is copied.
    expect(find.text('กำลังตัดตอนที่ 1 จาก 5 · 0%'), findsOneWidget);
    fixture.lastRequest!.onPartProgress!(const ClipSegmentProgress(
        completedParts: 2,
        totalParts: 5,
        partFraction: .37,
        overallFraction: .47));
    await tester.pump();
    expect(find.text('กำลังตัดตอนที่ 3 จาก 5 · 37%'), findsOneWidget);
    fixture.lastRequest!.onPartProgress!(const ClipSegmentProgress(
        completedParts: 5, totalParts: 5, partFraction: 0, overallFraction: 1));
    await tester.pump();
    expect(find.text('กำลังบันทึกร่าง 6 รายการ'), findsOneWidget);
    fixture.segmentGate!.complete(fixture.result(fixture.lastRequest!));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
      if (_key('uploader-clip-split-progress').evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(_key('uploader-clip-split-progress'), findsNothing);
    expect(_key('uploader-step-caption'), findsOneWidget);
  });

  for (final outcome in ['stopped', 'storage', 'failed']) {
    final cancel = outcome == 'stopped';
    testWidgets('a $outcome split scrolls its notice into view',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      final awake = <bool>[];
      final previousAwake = PostDeeScreenAwake.setter;
      PostDeeScreenAwake.setter = (keepOn) async => awake.add(keepOn);
      addTearDown(() => PostDeeScreenAwake.setter = previousAwake);
      fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
      fixture.segmentGate = Completer<ClipSegmentBatchResult>();
      await fixture.mountOnClip(tester);
      await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
      await _tap(tester, 'uploader-clip-split-open');
      await tester.ensureVisible(_key('clip-split-confirm'));
      await tester.tap(_key('clip-split-confirm'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('กำลังเตรียมชุดคลิป'), findsOneWidget);
      if (cancel) {
        await tester.tap(_key('uploader-clip-split-cancel'));
        await tester.pump();
        fixture.segmentGate!.complete(fixture.result(fixture.lastRequest!));
      } else if (outcome == 'storage') {
        fixture.segmentGate!.completeError(
            const FileSystemException('No space left on device'));
      } else {
        // A clip the splitter rejects is not a storage problem; telling the
        // seller to free space sent them the wrong way (POCO M6 Pro report).
        fixture.segmentGate!.completeError(const ClipSegmentException(
            'ช่วงเวลาที่แบ่งคลิปไม่ถูกต้อง กรุณาเลือกใหม่'));
      }
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      final message = switch (outcome) {
        'stopped' => 'หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง',
        'storage' =>
          'แบ่งคลิปไม่สำเร็จ ตรวจสอบพื้นที่ว่างแล้วลองใหม่ ต้นฉบับยังอยู่ในฉบับร่าง',
        _ => 'แบ่งคลิปไม่สำเร็จ ต้นฉบับยังอยู่ กรุณาลองอีกครั้ง',
      };
      // The screen stays on while the split runs (a sleeping HyperOS phone
      // froze the app mid-split) and is released when it ends.
      expect(awake, [true, false]);
      final notice = find.text(message);
      expect(notice, findsOneWidget);
      final view = tester.getRect(
          find.ancestor(of: notice, matching: find.byType(Scrollable)).first);
      final rect = tester.getRect(notice);
      expect(rect.top >= view.top && rect.bottom <= view.bottom, isTrue,
          reason: 'notice $rect should be inside the visible form $view');
      expect(_key('uploader-step-video'), findsOneWidget);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });
  }

  Future<void> prepare(WidgetTester tester, _Fixture fixture,
      {bool all = true}) async {
    fixture.initialVideo =
        fixture.makeVideo('unified-split.mp4', duration: 180);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    if (all) await _tap(tester, 'clip-split-same-parts');
    await _tap(tester, 'clip-split-confirm');
  }

  testWidgets('an edited AI caption for a clip set is remembered',
      (tester) async {
    final styles = _MemoryStyleStore();
    // Connected channels, so the caption's Next reaches review, where an
    // edited AI caption is remembered.
    final fixture = _Fixture()
      ..connected = true
      ..styleStore = styles
      ..generateCaption = (_) async => const RealClipCaptionResult(
            caption: 'ข้อความจาก AI สำหรับทุกตอน',
            captionOptions: [],
            hooks: [],
            hashtags: ['#รีวิว'],
            seoKeywords: [],
            searchTitle: 'คลิป',
            source: RealClipCaptionSource(
                videoS3Key: 'uploads/clip.mp4',
                mode: 'AUDIO_ONLY',
                selectedFrameCount: 0),
            quota: RealClipCaptionQuota(
                limit: 120, usedThisMonth: 1, remainingThisMonth: 119),
          );
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    expect(_key('uploader-step-caption'), findsOneWidget);
    await generateCaption(tester);
    expect(
        tester
            .widget<TextField>(_key('uploader-caption-field'))
            .controller!
            .text,
        startsWith('ข้อความจาก AI สำหรับทุกตอน'));
    await tester.enterText(
        _key('uploader-caption-field'), 'ทุกตอนใช้ข้อความที่ฉันแก้เองค่ะ');
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-review'), findsOneWidget);
    expect(styles.profile.style.examples, ['ทุกตอนใช้ข้อความที่ฉันแก้เองค่ะ']);
    expect(fixture.apiWrites, 0);
  });

  testWidgets(
      'a clip set landing on the caption step prepares the AI caption on the '
      'phone at once and uploads nothing', (tester) async {
    // On a real phone (2026-12-04) the preparation only began at the tap and
    // left the AI too little of the time limit.
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(fixture.frameExtractions, 1);
    expect(fixture.apiWrites, 0);

    // Reopening the saved set lands on the caption step and prepares too.
    await _tap(tester, 'uploader-save-draft-button');
    final group = (await fixture.store.listClipGroups()).single;
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(fixture.frameExtractions, 2);
    expect(fixture.apiWrites, 0);
  });

  testWidgets('the AI YouTube title reaches every part and survives reopening',
      (tester) async {
    RealClipCaptionResult answer(String caption, String? title) =>
        RealClipCaptionResult(
          caption: caption,
          captionOptions: const [],
          hooks: const [],
          hashtags: const [],
          seoKeywords: const [],
          searchTitle: caption,
          youtubeTitle: title,
          source: const RealClipCaptionSource(
              videoS3Key: 'uploads/clip.mp4',
              mode: 'AUDIO_ONLY',
              selectedFrameCount: 0),
          quota: const RealClipCaptionQuota(
              limit: 120, usedThisMonth: 1, remainingThisMonth: 119),
        );
    final answers = [
      answer('ข้อความจาก AI สำหรับทุกตอน', 'ชื่อ YouTube จาก AI'),
    ];
    final fixture = _Fixture()
      ..generateCaption = (_) async => answers.removeAt(0);
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    await generateCaption(tester);
    await _tap(tester, 'uploader-save-draft-button');
    final group = (await fixture.store.listClipGroups()).single;
    List<String> partTitles() => [
          for (final item in group.items)
            fixture.store.drafts[item.draftId]!.platformSettings.youtubeAiTitle,
        ];
    expect(partTitles(), everyElement('ชื่อ YouTube จาก AI'));
    expect(
        fixture.store.drafts[group.items.first.draftId]!.platformSettings
            .resolvedForCaption('ข้อความจาก AI สำหรับทุกตอน')
            .youtubeTitle,
        'ชื่อ YouTube จาก AI');

    // Reopening the set keeps the title; saving again does not drop it.
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
    await tester.enterText(
        _key('uploader-caption-field'), 'ข้อความจาก AI ที่แก้นิดหน่อย');
    await _tap(tester, 'uploader-save-draft-button');
    expect(partTitles(), everyElement('ชื่อ YouTube จาก AI'));

    // A newer AI caption without a title takes the old one off every part.
    answers.add(answer('ข้อความรอบใหม่', null));
    await generateCaption(tester);
    final apply = _key('uploader-shared-ai-apply');
    if (apply.evaluate().isNotEmpty) await _tap(tester, 'uploader-shared-ai-apply');
    await _tap(tester, 'uploader-save-draft-button');
    expect(answers, isEmpty);
    expect(partTitles(), everyElement(isEmpty));
    expect(fixture.apiWrites, 0);
  });

  Future<void> chooseCaptionPlatform(
      WidgetTester tester, SocialPlatform platform) async {
    await revealVideoEnglishControl(
        tester, _key('clip-group-caption-platform'));
    await _tap(tester, 'clip-group-caption-platform');
    await tester.tap(find.text(platform.label).last);
    await tester.pumpAndSettle();
  }

  Future<Finder> captionField(WidgetTester tester, _Fixture fixture,
      SocialPlatform platform, int part) async {
    await chooseCaptionPlatform(tester, platform);
    final group = (await fixture.store.listClipGroups()).single;
    final members = group.items
        .where((item) => item.platformApiValues.contains(platform.apiValue))
        .toList();
    final field = _key(members.length == 1
        ? 'uploader-caption-${platform.apiValue}'
        : 'clip-group-platform-caption-${members[part].draftId}-${platform.apiValue}');
    await revealVideoEnglishControl(tester, field);
    return field;
  }

  Future<void> progress(WidgetTester tester, int index) async {
    await revealVideoEnglishControl(tester, _key('uploader-progress-$index'),
        header: true);
    await _tap(tester, 'uploader-progress-$index');
  }

  testWidgets(
      'new split keeps Create post and Caption Back opens Clip in the same wizard',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    expect(find.text('สร้างโพสต์ใหม่'), findsOneWidget);
    final state = tester.state(find.byType(UploaderScreen));
    final route = ModalRoute.of(tester.element(find.byType(UploaderScreen)));
    final group = (await fixture.store.listClipGroups()).single;
    final original = fixture.store.drafts[group.sourceDraftId];
    await tester.enterText(_key('uploader-caption-field'), 'Keep this caption');
    await _tap(tester, 'uploader-wizard-back');
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(_key('uploader-exit-dialog'), findsNothing);
    expect(find.byType(ClipSplitScreen), findsNothing);
    expect(_key('uploader-clip-split-open'), findsNothing);
    await revealVideoEnglishControl(
        tester, _key('uploader-video-preview-picker'));
    expect(
        tester
            .widget<TextButton>(_key('uploader-video-preview-picker'))
            .onPressed,
        isNull);
    await revealVideoEnglishControl(tester, _key('uploader-prepared-clips'));
    expect(_key('uploader-prepared-clips'), findsOneWidget);
    expect(tester.state(find.byType(UploaderScreen)), same(state));
    expect(ModalRoute.of(tester.element(find.byType(UploaderScreen))),
        same(route));
    await progress(tester, 1);
    expect(
        tester
            .widget<TextField>(_key('uploader-caption-field'))
            .controller!
            .text,
        'Keep this caption');
    expect(fixture.store.drafts[group.sourceDraftId], same(original));
    expect(fixture.segmentCalls, 1);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'split progress roundtrip preserves part captions destinations schedules and identities',
      (tester) async {
    final fixture = _Fixture()
      ..connected = true
      ..currentTime = DateTime(2026, 11, 12, 10);
    addTearDown(fixture.dispose);
    await prepare(tester, fixture, all: false);
    final prepared = (await fixture.store.listClipGroups()).single;
    // Splitting uses the screen's clock like every later save, so a group
    // is never created after its own edits (real time is later than this
    // fixed time).
    expect(prepared.createdAt, fixture.currentTime!.toUtc());
    final source = fixture.store.drafts[prepared.sourceDraftId]!;
    fixture.durations[source.videoPath] = 180;
    final schedules = <String, DateTime>{};
    final before = Map.of(fixture.store.drafts);
    for (final item in prepared.items) {
      final at = DateTime(2026, 11, 15 + item.index, 12).toUtc();
      schedules[item.draftId] = at;
      final draft = fixture.store.drafts[item.draftId]!;
      await fixture.store.saveDraft(clipGroupMemberSaveRequest(draft,
          caption: 'Main caption',
          scheduledAt: at,
          replaceSchedule: true,
          platformSettings: draft.platformSettings.copyWith(
            usePlatformCaptions: true,
            facebookPublishMode: FacebookPublishMode.publish,
            platformCaptions: {
              for (final platform in SocialPlatform.values)
                if (item.platformApiValues.contains(platform.apiValue))
                  platform: '${platform.apiValue} part ${item.index}',
            },
          ),
          now: fixture.currentTime!));
    }
    await fixture.store.saveClipGroup(
        prepared.copyWith(
            sharedCaption: 'Main caption',
            selectedPlatformApiValues: {'FACEBOOK_REELS', 'INSTAGRAM_REELS'},
            deliveryMode: ClipGroupDeliveryMode.scheduled,
            items: [
              for (final item in prepared.items)
                item.copyWith(scheduledAt: schedules[item.draftId])
            ]),
        expectedRevision: prepared.revision);
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = prepared.sourceDraftId;
    await fixture.mount(tester);
    expect(find.text('แก้ไขฉบับร่าง'), findsOneWidget);
    final state = tester.state(find.byType(UploaderScreen));
    final route = ModalRoute.of(tester.element(find.byType(UploaderScreen)));
    final firstFacebook = prepared.items.first;
    final field =
        await captionField(tester, fixture, SocialPlatform.facebookReels, 0);
    await tester.enterText(field, 'Edited first Facebook part');
    FocusManager.instance.primaryFocus?.unfocus();
    for (final index in [0, 1, 2, 3]) {
      await progress(tester, index);
      expect(
          _key('uploader-step-${[
            'video',
            'caption',
            'platforms',
            'review'
          ][index]}'),
          findsOneWidget);
      expect(_key('uploader-exit-dialog'), findsNothing);
      expect(find.byType(ClipSplitScreen), findsNothing);
      expect(tester.state(find.byType(UploaderScreen)), same(state));
      expect(ModalRoute.of(tester.element(find.byType(UploaderScreen))),
          same(route));
      if (index == 3) {
        expect(_key('uploader-progress-complete-2'), findsOneWidget,
            reason:
                '90-second Facebook parts are ready even though the source is 180 seconds');
      }
    }
    // A part's schedule and summary live in its sheet, opened from its row.
    await _tap(tester, 'clip-group-part-row-${firstFacebook.draftId}');
    await _tap(tester, 'clip-group-date-${firstFacebook.draftId}');
    await tester.tap(find.text('20'));
    await tester.tap(find.text('ตกลง'));
    await tester.pumpAndSettle();
    final editChannels = find.descendant(
        of: _key('clip-group-review-item-${firstFacebook.draftId}'),
        matching: _key('publish-review-edit-platforms'));
    await revealVideoEnglishControl(tester, editChannels);
    await tester.tap(editChannels);
    await tester.pumpAndSettle();
    expect(_key('uploader-step-platforms'), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(UploaderScreen))),
        same(route));
    await progress(tester, 0);
    schedules[firstFacebook.draftId] = DateTime(2026, 11, 20, 12).toUtc();
    for (final index in [3, 2, 1, 0, 1]) {
      await progress(tester, index);
      expect(_key('uploader-exit-dialog'), findsNothing);
      expect(ModalRoute.of(tester.element(find.byType(UploaderScreen))),
          same(route));
    }
    final saved = (await fixture.store.listClipGroups()).single;
    expect(saved.id, prepared.id);
    expect(saved.sourceDraftId, prepared.sourceDraftId);
    expect(saved.sharedCaption, 'Main caption');
    expect(saved.selectedPlatforms, {'FACEBOOK_REELS', 'INSTAGRAM_REELS'});
    expect(saved.deliveryMode, ClipGroupDeliveryMode.scheduled);
    expect(fixture.store.drafts[prepared.sourceDraftId], same(source));
    expect(fixture.store.drafts.keys.toSet(), before.keys.toSet());
    for (final item in saved.items) {
      final draft = fixture.store.drafts[item.draftId]!;
      final original = before[item.draftId]!;
      expect(draft.submissionRequestId, original.submissionRequestId);
      expect(draft.videoPath, original.videoPath);
      expect(draft.mediaContentFingerprint, original.mediaContentFingerprint);
      expect(draft.uploadedMedia, original.uploadedMedia);
      expect(item.scheduledAt, schedules[item.draftId]);
      expect(draft.scheduledAt, schedules[item.draftId]);
      for (final platform in SocialPlatform.values.where(
          (platform) => item.platformApiValues.contains(platform.apiValue))) {
        expect(
            draft.platformSettings.platformCaptions[platform],
            item.draftId == firstFacebook.draftId &&
                    platform == SocialPlatform.facebookReels
                ? 'Edited first Facebook part'
                : '${platform.apiValue} part ${item.index}');
      }
    }
    expect(fixture.segmentCalls, 1);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'split uses one caption page and keeps every part in sync without tabs',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(_key('clip-group-caption-scopes'), findsNothing);
    expect(_key('uploader-platform-captions-toggle'), findsOneWidget);
    expect(_key('uploader-ai-generate-button'), findsOneWidget);
    expect(_key('uploader-ai-settings-button'), findsOneWidget);
    final group = (await fixture.store.listClipGroups()).single;
    final original = fixture.store.drafts[group.sourceDraftId];
    await tester.enterText(
        _key('uploader-caption-field'), 'ทุกตอนใช้ข้อความนี้');
    await _tap(tester, 'uploader-save-draft-button');
    final saved = (await fixture.store.listClipGroups()).single;
    expect(saved.sharedCaption, 'ทุกตอนใช้ข้อความนี้');
    for (final item in saved.items) {
      expect(item.usesSharedCaption, isTrue);
      expect(fixture.store.drafts[item.draftId]!.caption, saved.sharedCaption);
    }
    expect(fixture.store.drafts[group.sourceDraftId], same(original));
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    expect(
        tester
            .widget<TextField>(_key('uploader-caption-field'))
            .controller!
            .text,
        saved.sharedCaption);
    expect(_key('clip-group-caption-scopes'), findsNothing);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'legacy different and explicitly blank part captions stay until explicit reconciliation',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    await tester.enterText(
        _key('uploader-caption-field'), 'Shared new caption');
    await _tap(tester, 'uploader-save-draft-button');
    var group = (await fixture.store.listClipGroups()).single;
    final last = group.items.last;
    await fixture.store.saveDraft(clipGroupMemberSaveRequest(
        fixture.store.drafts[last.draftId]!,
        caption: '',
        now: DateTime.now()));
    group = await fixture.store.saveClipGroup(
        group.copyWith(items: [
          for (final item in group.items)
            item.draftId == last.draftId
                ? item.copyWith(usesSharedCaption: false)
                : item,
        ]),
        expectedRevision: group.revision);
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    await revealVideoEnglishControl(tester, _key('clip-group-legacy-captions'));
    expect(_key('clip-group-legacy-captions'), findsOneWidget);
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    final legacyPart = await captionField(
        tester,
        fixture,
        SocialPlatform.tiktok,
        group.items.indexWhere((item) => item.draftId == last.draftId));
    expect(tester.widget<TextField>(legacyPart).controller!.text, '',
        reason: 'Categorizing must keep an explicitly blank legacy part');
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    await _tap(tester, 'uploader-save-draft-button');
    expect(fixture.store.drafts[last.draftId]!.caption, '');
    await _tap(tester, 'uploader-wizard-next');
    // Still on the caption step; its title may be scrolled above the part
    // opening fields.
    expect(find.byKey(const ValueKey('uploader-step-caption'), skipOffstage: false),
        findsOneWidget);
    await revealVideoEnglishControl(tester, _key('clip-group-unify-captions'));
    await _tap(tester, 'clip-group-unify-captions');
    await _tap(tester, 'uploader-save-draft-button');
    final saved = (await fixture.store.listClipGroups()).single;
    expect(saved.items.every((item) => item.usesSharedCaption), isTrue);
    expect(fixture.store.drafts[last.draftId]!.caption, 'Shared new caption');
    expect(_key('clip-group-legacy-captions'), findsNothing);
    expect(fixture.apiWrites, 0);
  });

  for (final save in [false, true]) {
    testWidgets(
        'shared split caption Close ${save ? 'saves' : 'discards'} without changing backup',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      await prepare(tester, fixture);
      final group = (await fixture.store.listClipGroups()).single;
      final source = fixture.store.drafts[group.sourceDraftId];
      await tester.enterText(_key('uploader-caption-field'), 'ทุกตอนเหมือนกัน');
      await _tap(tester, 'uploader-close');
      expect(_key('uploader-exit-dialog'), findsOneWidget);
      await tester.tap(find.text(save ? 'บันทึกและออก' : 'ออกโดยไม่บันทึก'));
      await tester.pumpAndSettle();
      expect(find.byType(UploaderScreen), findsNothing);
      expect(fixture.store.drafts[group.sourceDraftId], same(source));
      final saved = (await fixture.store.listClipGroups()).single;
      expect(saved.sharedCaption, save ? 'ทุกตอนเหมือนกัน' : '');
      for (final item in saved.items) {
        expect(
            fixture.store.drafts[item.draftId]!.caption, saved.sharedCaption);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      fixture.initialVideo = null;
      fixture.initialDraftId = group.sourceDraftId;
      await fixture.mount(tester);
      expect(
          tester
              .widget<TextField>(_key('uploader-caption-field'))
              .controller!
              .text,
          saved.sharedCaption);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'normal channel selection changes a prepared subset and review stays inside wizard',
      (tester) async {
    final fixture = _Fixture()..connected = true;
    addTearDown(fixture.dispose);
    await prepare(tester, fixture, all: false);
    await tester.enterText(
        _key('uploader-caption-field'), 'Caption for all channels');
    // The set's channels step comes first in the order; the header reaches
    // it from the caption.
    await progress(tester, 2);
    expect(_key('uploader-step-platforms'), findsOneWidget);
    expect(_key('uploader-select-all-platforms'), findsOneWidget);
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-FACEBOOK_REELS'));
    await _tap(tester, 'uploader-platform-FACEBOOK_REELS');
    expect(find.text('เลือกแล้ว 3 ช่องทาง'), findsOneWidget);
    await _tap(tester, 'uploader-save-draft-button');
    final saved = (await fixture.store.listClipGroups()).single;
    expect(saved.selectedPlatforms,
        {'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    expect(saved.items, hasLength(3));
    expect(saved.activeItems, hasLength(1));
    expect(fixture.store.drafts, hasLength(4));
    // Next walks the set in order: channels, the prepared clips, the
    // caption, then review.
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-video'), findsOneWidget);
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-caption'), findsOneWidget);
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-review'), findsOneWidget);
    expect(_key('clip-group-embedded-review'), findsOneWidget);
    expect(_key('clip-group-review'), findsNothing);
    expect(_key('publish-review-confirm'), findsOneWidget);
    // Worded like a single post's confirm, counting the one part to send.
    expect(
        find.descendant(
            of: _key('publish-review-confirm'),
            matching: find.textContaining('1 ตอน')),
        findsOneWidget);
    // Back from review is the caption; the channels step is two Backs
    // further, before the prepared clips.
    await _tap(tester, 'uploader-wizard-back');
    expect(_key('uploader-step-caption'), findsOneWidget);
    await _tap(tester, 'uploader-wizard-back');
    expect(_key('uploader-step-video'), findsOneWidget);
    await _tap(tester, 'uploader-wizard-back');
    expect(_key('uploader-step-platforms'), findsOneWidget);
    await _tap(tester, 'uploader-select-all-platforms');
    await _tap(tester, 'uploader-save-draft-button');
    final restored = (await fixture.store.listClipGroups()).single;
    expect(restored.activeItems, hasLength(3));
    expect(restored.selectedPlatforms, hasLength(4));
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'review cover editing saves only that member and keeps source composer',
      (tester) async {
    final fixture = _Fixture()..connected = true;
    addTearDown(fixture.dispose);
    await prepare(tester, fixture, all: false);
    await tester.enterText(
        _key('uploader-caption-field'), 'Shared cover caption');
    // The caption is the last step before review.
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-review'), findsOneWidget);
    final group = (await fixture.store.listClipGroups()).single;
    final source = fixture.store.drafts[group.sourceDraftId];
    final member = group.items.first;
    final before = fixture.store.drafts[member.draftId]!;
    final image = fixture.makeVideo('member-cover.jpg');
    fixture.coverResult = CoverEditorResult(
        localImagePath: image.path,
        sizeBytes: image.sizeBytes,
        design: const CoverDesign(text: 'Part cover', coverFrameTimeMs: 450));
    await _tap(tester, 'clip-group-part-row-${member.draftId}');
    await revealVideoEnglishControl(
        tester, _key('clip-group-cover-${member.draftId}'));
    await _tap(tester, 'clip-group-cover-${member.draftId}');
    expect(fixture.coverRequests, hasLength(1));
    expect(fixture.coverRequests.single.videoFile.path, before.videoPath);
    expect(
        fixture.coverRequests.single.platforms, [SocialPlatform.facebookReels]);
    final saved = fixture.store.drafts[member.draftId]!;
    expect(saved.cover!.design.text, 'Part cover');
    expect(saved.cover!.design.coverFrameTimeMs, 450);
    expect(saved.caption, 'Shared cover caption');
    expect(saved.submissionRequestId, before.submissionRequestId);
    expect(saved.platformApiValues, before.platformApiValues);
    expect(fixture.store.drafts[group.sourceDraftId], same(source));
    expect(
        group.items
            .skip(1)
            .every((item) => fixture.store.drafts[item.draftId]!.cover == null),
        isTrue);
    expect(_key('clip-group-embedded-review'), findsOneWidget);
    await _tap(tester, 'clip-group-part-sheet-done');
    await _tap(tester, 'uploader-wizard-back');
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(_key('uploader-caption-field'))
            .controller!
            .text,
        'Shared cover caption');
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'composer refuses missing backup media without adopting another '
      'clip or writing drafts', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo =
        fixture.makeVideo('missing-backup.mp4', duration: 180);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    // Keep only Facebook so the backup is the only draft referencing this
    // test-owned input file; the two encoded member fixtures stay readable.
    await _tap(tester, 'clip-split-edit-channels');
    await _tap(tester, 'clip-split-channel-TIKTOK');
    await _tap(tester, 'clip-split-channel-YOUTUBE_SHORTS');
    await _tap(tester, 'clip-split-channel-INSTAGRAM_REELS');
    await _tap(tester, 'clip-split-channels-close');
    await _tap(tester, 'clip-split-confirm');
    final group =
        (await (fixture.store as ClipGroupDraftStore).listClipGroups()).single;
    final before = group.toJson();
    final source = fixture.store.drafts[group.sourceDraftId]!;
    final memberSnapshots = {
      for (final item in group.items)
        item.draftId: fixture.store.drafts[item.draftId],
    };
    await tester.pumpWidget(const SizedBox.shrink());
    // makeVideo owns this temporary file and registers an existence-aware
    // teardown. No owner/device data is involved in this failure fixture.
    final missing = File(source.videoPath);
    expect(missing.parent.parent.absolute.path,
        Directory.systemTemp.absolute.path);
    missing.deleteSync();
    final writesBefore = fixture.store.savedRequests.length;
    fixture.initialVideo = fixture.makeVideo('unrelated.mp4', duration: 30);
    fixture.initialDraftId = null;
    await fixture.mount(tester);
    await _tap(tester, 'uploader-open-drafts');
    await _tap(tester, 'publish-draft-${group.sourceDraftId}');
    // The composer opened with a clip, so it asks to keep that post first.
    await leaveUnsavedPostIfAsked(tester);
    expect(_key('clip-group-caption-scopes'), findsNothing);
    expect(_key('uploader-step-caption'), findsNothing);
    expect(_key('uploader-ai-generate-button'), findsNothing);
    // The current post stays as it was; its clip is shown on the clip step.
    await goToUploaderStep(tester, 0);
    expect(find.text('unrelated.mp4'), findsWidgets);
    expect(fixture.store.savedRequests, hasLength(writesBefore));
    expect(
        (await (fixture.store as ClipGroupDraftStore).loadClipGroup(group.id))!
            .toJson(),
        before);
    for (final item in group.items) {
      expect(fixture.store.drafts[item.draftId],
          same(memberSnapshots[item.draftId]));
      expect(File(fixture.store.drafts[item.draftId]!.videoPath).existsSync(),
          isTrue);
    }
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'categorized captions including explicit blanks survive navigation and reopen',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    final group = (await fixture.store.listClipGroups()).single;
    final source = fixture.store.drafts[group.sourceDraftId];
    await tester.enterText(_key('uploader-caption-field'), 'Main caption');
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    for (var i = 0; i < group.items.length; i++) {
      await tester.enterText(
          await captionField(tester, fixture, SocialPlatform.tiktok, i),
          'TikTok caption for every part');
      await tester.enterText(
          await captionField(tester, fixture, SocialPlatform.instagramReels, i),
          '');
    }
    await _tap(tester, 'uploader-save-draft-button');
    for (final item in group.items) {
      final settings = fixture.store.drafts[item.draftId]!.platformSettings;
      expect(settings.usePlatformCaptions, isTrue);
      expect(settings.platformCaptions[SocialPlatform.tiktok],
          'TikTok caption for every part');
      expect(
          settings.platformCaptions.containsKey(SocialPlatform.instagramReels),
          isTrue);
      expect(settings.platformCaptions[SocialPlatform.instagramReels], '');
      expect(fixture.store.drafts[item.draftId]!.platformApiValues,
          item.platformApiValues);
    }
    expect(fixture.store.drafts[group.sourceDraftId], same(source));
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    expect(
        tester
            .widget<SwitchListTile>(_key('uploader-platform-captions-toggle'))
            .value,
        isTrue);
    final reopened =
        await captionField(tester, fixture, SocialPlatform.tiktok, 0);
    expect(tester.widget<TextField>(reopened).controller!.text,
        'TikTok caption for every part');
    expect(_key('clip-group-legacy-captions'), findsNothing);
    expect(fixture.apiWrites, 0);
  });

  testWidgets(
      'saved per-channel text survives switching shared mode off and reopening',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture);
    final group = (await fixture.store.listClipGroups()).single;
    await tester.enterText(_key('uploader-caption-field'), 'Shared');
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    for (var i = 0; i < group.items.length; i++) {
      await tester.enterText(
          await captionField(tester, fixture, SocialPlatform.tiktok, i),
          'Keep inactive text');
    }
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    await _tap(tester, 'uploader-save-draft-button');
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    expect(
        tester
            .widget<SwitchListTile>(_key('uploader-platform-captions-toggle'))
            .value,
        isFalse);
    await _tap(tester, 'uploader-save-draft-button');
    for (final item in group.items) {
      expect(
          fixture.store.drafts[item.draftId]!.platformSettings
              .platformCaptions[SocialPlatform.tiktok],
          'Keep inactive text');
    }
    await _tap(tester, 'uploader-platform-captions-toggle');
    final restored =
        await captionField(tester, fixture, SocialPlatform.tiktok, 0);
    expect(tester.widget<TextField>(restored).controller!.text,
        'Keep inactive text');
    expect(fixture.apiWrites, 0);
  });

  testWidgets('separate captions group channels before their split parts',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('en'));
    addTearDown(fixture.dispose);
    await prepare(tester, fixture, all: false);
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    expect(_key('clip-group-caption-platform'), findsOneWidget);
    expect(_key('clip-group-caption-scopes'), findsNothing);
    await chooseCaptionPlatform(tester, SocialPlatform.tiktok);
    expect(_key('uploader-caption-TIKTOK'), findsOneWidget);
    expect(_key('uploader-caption-YOUTUBE_SHORTS'), findsNothing);
    await chooseCaptionPlatform(tester, SocialPlatform.facebookReels);
    final group = (await fixture.store.listClipGroups()).single;
    final facebookParts = group.items
        .where((item) => item.platformApiValues.contains('FACEBOOK_REELS'))
        .toList();
    expect(facebookParts, hasLength(2));
    for (final item in facebookParts) {
      expect(_key('clip-group-platform-caption-${item.draftId}-FACEBOOK_REELS'),
          findsOneWidget);
    }
    expect(_key('uploader-caption-TIKTOK'), findsNothing);
    await chooseCaptionPlatform(tester, SocialPlatform.youtubeShorts);
    expect(_key('uploader-caption-YOUTUBE_SHORTS'), findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'categorized part captions save independently and reopen unchanged',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await prepare(tester, fixture, all: false);
    final group = (await fixture.store.listClipGroups()).single;
    final original = fixture.store.drafts[group.sourceDraftId];
    await tester.enterText(_key('uploader-caption-field'), 'Shared base');
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    await chooseCaptionPlatform(tester, SocialPlatform.facebookReels);
    final parts = group.items
        .where((item) => item.platformApiValues.contains('FACEBOOK_REELS'))
        .toList();
    for (var i = 0; i < parts.length; i++) {
      final field = _key(
          'clip-group-platform-caption-${parts[i].draftId}-FACEBOOK_REELS');
      await revealVideoEnglishControl(tester, field);
      await tester.enterText(field, i == 0 ? 'First Facebook part' : '');
    }
    await _tap(tester, 'uploader-save-draft-button');
    expect(
        fixture.store.drafts[parts.first.draftId]!.platformSettings
            .platformCaptions[SocialPlatform.facebookReels],
        'First Facebook part');
    expect(
        fixture.store.drafts[parts.last.draftId]!.platformSettings
            .platformCaptions[SocialPlatform.facebookReels],
        '');
    expect(fixture.store.drafts[group.sourceDraftId], same(original));
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    await chooseCaptionPlatform(tester, SocialPlatform.facebookReels);
    expect(
        tester
            .widget<TextField>(_key(
                'clip-group-platform-caption-${parts.first.draftId}-FACEBOOK_REELS'))
            .controller!
            .text,
        'First Facebook part');
    expect(
        tester
            .widget<TextField>(_key(
                'clip-group-platform-caption-${parts.last.draftId}-FACEBOOK_REELS'))
            .controller!
            .text,
        '');
    expect(_key('clip-group-unify-captions'), findsNothing);
    final reset =
        'clip-group-platform-custom-${parts.first.draftId}-FACEBOOK_REELS';
    await revealVideoEnglishControl(tester, _key(reset));
    await _tap(tester, reset);
    expect(
        tester
            .widget<TextField>(_key(
                'clip-group-platform-caption-${parts.first.draftId}-FACEBOOK_REELS'))
            .controller!
            .text,
        'Shared base');
    expect(
        tester
            .widget<TextField>(_key(
                'clip-group-platform-caption-${parts.last.draftId}-FACEBOOK_REELS'))
            .controller!
            .text,
        '');
    await _tap(tester, 'uploader-save-draft-button');
    final resetDraft = fixture.store.drafts[parts.first.draftId]!;
    expect(
        resetDraft.platformSettings.platformCaptions
            .containsKey(SocialPlatform.facebookReels),
        isFalse);
    expect(
        resetDraft.platformSettings
            .effectiveCaption(SocialPlatform.facebookReels, resetDraft.caption),
        'Shared base');
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  for (final leavePartEmpty in [false, true]) {
    testWidgets(
        'review validates categorized captions ${leavePartEmpty ? 'with an empty part' : 'without a main caption'}',
        (tester) async {
      final fixture = _Fixture(locale: const Locale('en'))..connected = true;
      addTearDown(fixture.dispose);
      await prepare(tester, fixture, all: false);
      final group = (await fixture.store.listClipGroups()).single;
      await revealVideoEnglishControl(
          tester, _key('uploader-platform-captions-toggle'));
      await _tap(tester, 'uploader-platform-captions-toggle');
      for (final platform in [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels
      ]) {
        final count = group.items
            .where((item) => item.platformApiValues.contains(platform.apiValue))
            .length;
        for (var part = 0; part < count; part++) {
          await tester.enterText(
              await captionField(tester, fixture, platform, part),
              leavePartEmpty &&
                      platform == SocialPlatform.facebookReels &&
                      part == 1
                  ? ''
                  : '${platform.label} caption ${part + 1}');
        }
      }
      // The caption's Next enters review; a caption problem keeps the
      // seller on the caption step.
      await _tap(tester, 'uploader-wizard-next');
      expect(_key('clip-group-embedded-review'),
          leavePartEmpty ? findsNothing : findsOneWidget);
      if (leavePartEmpty) {
        // The step's title may sit above the scrolled list; its body is
        // the caption step's.
        expect(_key('uploader-step-body-1'), findsOneWidget);
        expect(find.text('Add a Facebook Reels caption before posting'),
            findsOneWidget);
      }
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });
  }

  // Owner report 2026-12-11: typing the first letter removed the red notice
  // and the part's caption box lost its keyboard.
  testWidgets('typing an empty part caption keeps the keyboard',
      (tester) async {
    final fixture = _Fixture(locale: const Locale('en'))..connected = true;
    addTearDown(fixture.dispose);
    await prepare(tester, fixture, all: false);
    final group = (await fixture.store.listClipGroups()).single;
    await revealVideoEnglishControl(
        tester, _key('uploader-platform-captions-toggle'));
    await _tap(tester, 'uploader-platform-captions-toggle');
    for (final platform in [
      SocialPlatform.tiktok,
      SocialPlatform.youtubeShorts,
      SocialPlatform.instagramReels,
      SocialPlatform.facebookReels
    ]) {
      final count = group.items
          .where((item) => item.platformApiValues.contains(platform.apiValue))
          .length;
      for (var part = 0; part < count; part++) {
        if (platform == SocialPlatform.facebookReels && part == 1) continue;
        await tester.enterText(
            await captionField(tester, fixture, platform, part),
            '${platform.label} caption ${part + 1}');
      }
    }
    await _tap(tester, 'uploader-wizard-next');
    final notice = find.text('Add a Facebook Reels caption before posting');
    expect(notice, findsOneWidget);

    final field =
        await captionField(tester, fixture, SocialPlatform.facebookReels, 1);
    await tester.showKeyboard(field);
    await tester.pump();
    EditableText editable() => tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)));
    expect(editable().focusNode.hasFocus, isTrue);

    tester.testTextInput.enterText('F');
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    expect(editable().focusNode.hasFocus, isTrue,
        reason: 'the box keeps its keyboard when the notice above it goes');
    tester.testTextInput.enterText('Fb');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Fb');
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English inline prompt uses translated actions', (tester) async {
    final fixture = _Fixture(locale: const Locale('en'));
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    expect(find.text('Split into parts'), findsOneWidget);
    expect(find.text('แบ่งเป็นหลายตอน'), findsNothing);
  });

  testWidgets('saving a set shows one draft entry and reopens the entire set',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    await _tap(tester, 'clip-split-confirm');
    expect(_key('uploader-step-caption'), findsOneWidget);
    await _tap(tester, 'uploader-save-draft-button');
    final groups =
        await (fixture.store as ClipGroupDraftStore).listClipGroups();
    expect(groups, hasLength(1));
    final group = groups.single;
    expect(group.items, hasLength(6));
    await tester.binding.handlePopRoute();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(_key('uploader-exit-dialog'), findsNothing);
    await _tap(tester, 'uploader-close');
    expect(find.text('Uploader test home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = null;
    await fixture.mount(tester);
    expect(find.text('ฉบับร่าง (1)'), findsOneWidget);
    await openDraftsGrid(tester);
    // The source and its six parts are one tile with a clip-set badge.
    expect(draftGridTiles, findsOneWidget);
    expect(_key('publish-draft-group-${group.sourceDraftId}'), findsOneWidget);
    expect(draftGridTileLabel(tester, group.sourceDraftId),
        contains('ชุดคลิป 6 คลิป'));
    await _tap(tester, 'publish-draft-${group.sourceDraftId}');
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(fixture.store.drafts, hasLength(7));
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    fixture.initialDraftId = group.sourceDraftId;
    await fixture.mount(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(fixture.apiWrites, 0);
  });

  testWidgets(
      'deleting a clip set and the drafts after it in one batch deletes them all',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    // Ordinary drafts saved long ago sit after the new set in the grid, so
    // the set is deleted first and the others must still go after it.
    PublishDraft plain(String id) {
      final video = fixture.makeVideo('$id.mp4');
      return PublishDraft(
        version: publishDraftManifestVersion,
        id: id,
        ownerUserId: videoEnglishOwner,
        submissionRequestId: 'submit_${List.filled(64, 'e').join()}',
        createdAt: DateTime.utc(2020, 1, id.length),
        updatedAt: DateTime.utc(2020, 1, id.length),
        videoPath: video.path,
        videoName: video.name,
        videoSizeBytes: video.sizeBytes,
        videoWidth: video.width,
        videoHeight: video.height,
        caption: '',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {},
      );
    }

    for (final draft in [plain('plain-a'), plain('plain-bb')]) {
      fixture.store.drafts[draft.id] = draft;
    }
    fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
    await fixture.mountOnClip(tester);
    await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
    await _tap(tester, 'uploader-clip-split-open');
    await _tap(tester, 'clip-split-confirm');
    await _tap(tester, 'uploader-save-draft-button');
    final group = (await fixture.store.listClipGroups()).single;
    await tester.pumpWidget(const SizedBox.shrink());
    fixture.initialVideo = null;
    await fixture.mount(tester);
    expect(find.text('ฉบับร่าง (3)'), findsOneWidget);

    await openDraftsGrid(tester);
    final tiles = [group.sourceDraftId, 'plain-a', 'plain-bb'];
    expect(tester.getTopLeft(draftGridTile(group.sourceDraftId)).dx,
        lessThan(tester.getTopLeft(draftGridTile('plain-a')).dx),
        reason: 'The set comes before the ordinary drafts in the grid');
    for (final id in tiles) {
      expect(draftGridTile(id), findsOneWidget, reason: id);
    }
    await deleteDraftsFromGrid(tester, [group.sourceDraftId, 'plain-a']);

    expect(draftGridTile(group.sourceDraftId), findsNothing);
    expect(draftGridTile('plain-a'), findsNothing);
    expect(draftGridTile('plain-bb'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(draftsGridDeleteResultKey),
            matching: find.text('ลบแล้ว 2 ฉบับร่าง')),
        findsOneWidget);
    expect(find.textContaining('ลบได้'), findsNothing,
        reason: 'No entry is reported as failed');
    expect(await fixture.store.listClipGroups(), isEmpty);
    expect(fixture.store.drafts.keys, ['plain-bb']);
    await closeDraftsGrid(tester);
    expect(find.text('ฉบับร่าง (1)'), findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  for (final sameOwner in [false, true]) {
    testWidgets(
        'stale ${sameOwner ? 'same-owner sign-in' : 'owner change'} cancels pending split',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      fixture.initialVideo = fixture.makeVideo('long.mp4', duration: 270);
      fixture.segmentGate = Completer<ClipSegmentBatchResult>();
      await fixture.mountOnClip(tester);
      await revealVideoEnglishControl(tester, _key('uploader-clip-split-open'));
      await _tap(tester, 'uploader-clip-split-open');
      await tester.ensureVisible(_key('clip-split-confirm'));
      await tester.tap(_key('clip-split-confirm'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(fixture.segmentCalls, 1);
      final sessions = PostDeeAuthSessionStore.instance;
      sessions.clear();
      sessions.signIn(AuthSession.authenticated(
          userId: sameOwner ? videoEnglishOwner : 'another-owner',
          idToken: 'new-sign-in'));
      expect(fixture.lastRequest!.isCancelled!(), isTrue);
      fixture.segmentGate!.complete(fixture.result(fixture.lastRequest!));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(fixture.store.savedRequests, hasLength(1));
      expect(fixture.store.savedRequests.single.videoName, 'long.mp4');
      expect(fixture.cleanups, 1);
      expect(fixture.apiWrites, 0);
      expect(find.byType(ClipSplitScreen), findsNothing);
    });
  }

  group('scissors on each split part (owner request 2026-12-11)', () {
    Future<ClipGroupDraft> backToClipStep(
        WidgetTester tester, _Fixture fixture) async {
      await prepare(tester, fixture);
      final group = (await fixture.store.listClipGroups()).single;
      await _tap(tester, 'uploader-wizard-back');
      await revealVideoEnglishControl(tester, _key('uploader-prepared-clips'));
      return group;
    }

    testWidgets('a part takes the editor\'s new clip within its channels',
        (tester) async {
      final requests = <ClipEditorRequest>[];
      var editCleanups = 0;
      late PickedVideoFile edited;
      final fixture = _Fixture()
        ..clipEditor = true
        ..openClipEditor = (_, request) async {
          requests.add(request);
          return ClipEditorResult(
              video: edited,
              edited: true,
              cleanup: () async => editCleanups++);
        };
      addTearDown(fixture.dispose);
      final group = await backToClipStep(tester, fixture);
      edited = fixture.makeVideo('edited-part.mp4',
          duration: 30, width: 720, height: 1280);
      final part = group.items.first;
      final before = {
        for (final item in group.items)
          item.draftId: fixture.store.drafts[item.draftId]!
      };
      for (final item in group.items) {
        expect(_key('uploader-prepared-clip-edit-${item.draftId}'),
            findsOneWidget);
      }

      await _tap(tester, 'uploader-prepared-clip-edit-${part.draftId}');
      // The editor opens on the part's own file, kept to its channels.
      final request = requests.single;
      expect(request.video.path, before[part.draftId]!.videoPath);
      expect(request.section, isNull);
      final platforms = SocialPlatform.values
          .where((p) => part.platformApiValues.contains(p.apiValue))
          .toList();
      final rules = [
        for (final platform in platforms) platformVideoDurationRule(platform)!
      ];
      expect(request.lengthLimit!.channels,
          [for (final platform in platforms) platform.label]);
      expect(request.lengthLimit!.maximumSeconds,
          rules.map(channelTrimMaximumSeconds).reduce(math.min));
      expect(request.lengthLimit!.minimumSeconds,
          rules.map(channelTrimMinimumSeconds).reduce(math.max));

      // Its new file replaces only that part's video.
      final saved = fixture.store.drafts[part.draftId]!;
      expect(saved.videoPath, edited.path);
      expect(saved.videoWidth, 720);
      expect(saved.videoHeight, 1280);
      expect(saved.caption, before[part.draftId]!.caption);
      expect(saved.clipGroupId, group.id);
      for (final item in group.items.skip(1)) {
        expect(fixture.store.drafts[item.draftId], same(before[item.draftId]));
      }
      final after = (await fixture.store.listClipGroups()).single;
      expect([for (final item in after.items) item.draftId],
          [for (final item in group.items) item.draftId]);
      expect(fixture.store.drafts[group.sourceDraftId]!.videoPath,
          isNot(edited.path));
      expect(editCleanups, 1);
      expect(find.text('บันทึกคลิปที่ตัดต่อแล้ว'), findsOneWidget);
      // Still on the clip step, with the part's scissors back.
      expect(_key('uploader-prepared-clips'), findsOneWidget);
      expect(_key('uploader-prepared-clip-edit-${part.draftId}'), findsOneWidget);
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closing the editor keeps the part as it was', (tester) async {
      var opened = 0;
      final fixture = _Fixture()
        ..clipEditor = true
        ..openClipEditor = (_, __) async {
          opened++;
          return null;
        };
      addTearDown(fixture.dispose);
      final group = await backToClipStep(tester, fixture);
      final part = group.items.last;
      final before = fixture.store.drafts[part.draftId];
      final saves = fixture.store.savedRequests.length;

      await _tap(tester, 'uploader-prepared-clip-edit-${part.draftId}');
      expect(opened, 1);
      expect(fixture.store.drafts[part.draftId], same(before));
      expect(fixture.store.savedRequests, hasLength(saves));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no scissors where the clip editor is not offered',
        (tester) async {
      final fixture = _Fixture();
      addTearDown(fixture.dispose);
      final group = await backToClipStep(tester, fixture);
      for (final item in group.items) {
        expect(
            _key('uploader-prepared-clip-edit-${item.draftId}'), findsNothing);
      }
    });
  });
}
