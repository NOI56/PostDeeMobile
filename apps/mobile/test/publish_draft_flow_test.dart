import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/drafts_grid_test_actions.dart';
import 'support/post_thumbnail_fakes.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_keep_post_test_actions.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'support/test_publish_media_identity.dart';

class _MemoryPublishDraftStore implements PublishDraftStore {
  _MemoryPublishDraftStore([
    Iterable<PublishDraft> initial = const [],
    this.persistedVideoFile,
    this.saveError,
  ]) {
    for (final draft in initial) {
      drafts[draft.id] = draft;
    }
  }

  final Map<String, PublishDraft> drafts = {};
  final File? persistedVideoFile;
  final Object? saveError;
  final List<PublishDraftSaveRequest> savedRequests = [];
  final List<String> deletedIds = [];

  @override
  Future<void> deleteDraft(String draftId) async {
    deletedIds.add(draftId);
    drafts.remove(draftId);
  }

  @override
  Future<void> deleteAllDrafts() async {
    deletedIds.addAll(drafts.keys);
    drafts.clear();
  }

  @override
  Future<List<PublishDraft>> listDrafts() async {
    final values = drafts.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return values;
  }

  @override
  Future<PublishDraft?> loadDraft(String draftId) async => drafts[draftId];

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    if (saveError case final error?) throw error;
    savedRequests.add(request);
    final storedVideo = persistedVideoFile ?? request.videoFile;
    final fingerprint = testPublishMediaFingerprint(request);
    final draft = PublishDraft(
      version: publishDraftManifestVersion,
      id: request.id,
      ownerUserId: 'firebase-user-a',
      submissionRequestId: _testSubmissionRequestId(request.id),
      createdAt: request.createdAt,
      updatedAt: request.updatedAt,
      videoPath: storedVideo.path,
      videoName: request.videoName,
      videoSizeBytes: storedVideo.lengthSync(),
      videoWidth: request.videoWidth,
      videoHeight: request.videoHeight,
      caption: request.caption,
      aiGuidance: request.aiGuidance,
      captionLanguage: request.captionLanguage,
      watermarkEnabled: request.watermarkEnabled,
      platformApiValues: request.platformApiValues,
      platformSettings: request.platformSettings,
      scheduledAt: request.scheduledAt,
      mediaContentFingerprint: fingerprint,
      uploadedMedia:
          request.uploadedMedia?.mediaContentFingerprint == fingerprint
              ? request.uploadedMedia
              : null,
    );
    drafts[draft.id] = draft;
    return draft;
  }
}

/// Saves like [_MemoryPublishDraftStore] and keeps the cover, as the file
/// store does. [savedRequests] lists only full saves; a receipt written in
/// place, without copying or hashing the media again, lands in
/// [receiptUpdates].
class _ReceiptInPlaceStore extends _MemoryPublishDraftStore
    implements PublishDraftUploadReceiptStore {
  _ReceiptInPlaceStore([super.initial]);

  /// Every in-place receipt asked for, written or declined.
  final List<PublishDraftSaveRequest> receiptRequests = [];
  final List<PublishDraftSaveRequest> receiptUpdates = [];
  bool declineReceipts = false;

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    final saved = await super.saveDraft(request);
    final image = request.coverImageFile;
    return drafts[saved.id] = _copyDraft(
      saved,
      updatedAt: saved.updatedAt,
      uploadedMedia: saved.uploadedMedia,
      cover: image == null
          ? null
          : PublishDraftCover(
              imagePath: image.path,
              sizeBytes: image.lengthSync(),
              design: request.coverDesign!,
              durationMs: request.coverDurationMs,
              sourceKind: request.coverSourceKind,
              sourceImagePath: request.coverSourceImageFile?.path,
              sourceImageName: request.coverSourceImageName,
            ),
    );
  }

  @override
  Future<PublishDraft?> updateUploadReceipt(
      PublishDraftSaveRequest request) async {
    receiptRequests.add(request);
    final current = drafts[request.id];
    final receipt = request.uploadedMedia;
    // Like the file store: only for the draft's own media files, when a
    // full save would compute the saved fingerprint and keep the receipt.
    if (declineReceipts ||
        current == null ||
        receipt == null ||
        request.videoFile.path != current.videoPath ||
        request.coverImageFile?.path != current.cover?.imagePath ||
        testPublishMediaFingerprint(request) !=
            current.mediaContentFingerprint ||
        receipt.mediaContentFingerprint != current.mediaContentFingerprint) {
      return null;
    }
    receiptUpdates.add(request);
    return drafts[request.id] = _copyDraft(current,
        updatedAt: request.updatedAt,
        uploadedMedia: receipt,
        cover: current.cover);
  }
}

PublishDraft _copyDraft(
  PublishDraft draft, {
  required DateTime updatedAt,
  required PublishDraftUploadedMedia? uploadedMedia,
  required PublishDraftCover? cover,
}) =>
    PublishDraft(
      version: draft.version,
      id: draft.id,
      ownerUserId: draft.ownerUserId,
      submissionRequestId: draft.submissionRequestId,
      createdAt: draft.createdAt,
      updatedAt: updatedAt,
      videoPath: draft.videoPath,
      videoName: draft.videoName,
      videoSizeBytes: draft.videoSizeBytes,
      videoWidth: draft.videoWidth,
      videoHeight: draft.videoHeight,
      caption: draft.caption,
      captionNeedsReview: draft.captionNeedsReview,
      captionLanguage: draft.captionLanguage,
      aiGuidance: draft.aiGuidance,
      watermarkEnabled: draft.watermarkEnabled,
      platformApiValues: draft.platformApiValues,
      platformSettings: draft.platformSettings,
      scheduledAt: draft.scheduledAt,
      cover: cover,
      mediaContentFingerprint: draft.mediaContentFingerprint,
      uploadedMedia: uploadedMedia,
      clipGroupId: draft.clipGroupId,
      isClipGroupSource: draft.isClipGroupSource,
      platformSchedulePlan: draft.platformSchedulePlan,
      channelTrimPlan: draft.channelTrimPlan,
    );

String _testSubmissionRequestId(String seed) {
  final encoded = seed.codeUnits
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  final digest = (encoded + List.filled(64, '0').join()).substring(0, 64);
  return 'submit_$digest';
}

Future<List<SocialConnectionResult>> _youtubeConnected() async => const [
      SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS',
        connected: true,
        externalAccountId: 'youtube-seller',
      ),
    ];

File _videoFixture() {
  final directory = Directory.systemTemp.createTempSync('publish-draft-flow-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  return File('${directory.path}${Platform.pathSeparator}clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 1));
}

Widget _app({
  required File video,
  required PublishDraftStore draftStore,
  Future<List<SocialConnectionResult>> Function()? loadConnections,
  Future<SubscriptionStatusResult> Function()? loadSubscription,
  Future<void> Function()? checkReadiness,
  Future<UploadResult> Function(CreateUploadRequest request)? createUpload,
  Future<void> Function(UploadResult upload, File file)? uploadVideo,
  Future<QueuedPostResult> Function(CreatePostRequest request)? createPost,
  ValueChanged<QueuedPostResult>? onPostAccepted,
  DateTime Function()? now,
  Future<PickedVideoFile?> Function()? pickVideo,
}) {
  return MaterialApp(
    home: Scaffold(
      body: UploaderScreen(
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        draftStore: draftStore,
        loadSocialConnections: loadConnections ?? _youtubeConnected,
        loadSubscription: loadSubscription,
        checkPublishingReadiness: checkReadiness,
        createUpload: createUpload,
        uploadVideoFile: uploadVideo,
        createPost: createPost,
        onPostAccepted: onPostAccepted,
        now: now ?? DateTime.now,
        pickVideo: pickVideo,
        initialVideoPath: video.path,
        initialVideoName: 'clip.mp4',
        initialVideoSizeBytes: video.lengthSync(),
        initialVideoWidth: 1080,
        initialVideoHeight: 1920,
      ),
    ),
  );
}

Future<void> _tapDraftButton(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('uploader-save-draft-button'));
  expect(button, findsOneWidget);
  expect(tester.widget<TextButton>(button).onPressed, isNotNull);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Finder get _uploaderScroll => find
    .descendant(
      of: find.byKey(const ValueKey('uploader-scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

const _proSubscription = SubscriptionStatusResult(
  userId: 'seller-pro',
  plan: 'PRO',
  status: 'ACTIVE',
  phoneVerified: true,
  requiresPhoneVerification: false,
  canUseFreePostQuota: false,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: true,
);

PublishDraft _readyDraft(
  File video, {
  String id = 'draft-ready',
  bool watermarkEnabled = false,
  PublishDraftCover? cover,
}) =>
    PublishDraft(
      version: publishDraftManifestVersion,
      id: id,
      ownerUserId: 'firebase-user-a',
      submissionRequestId: _testSubmissionRequestId(id),
      createdAt: DateTime.utc(2026, 8, 11, 1),
      updatedAt: DateTime.utc(2026, 8, 11, 2),
      videoPath: video.path,
      videoName: 'clip.mp4',
      videoSizeBytes: video.lengthSync(),
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'โพสต์จากฉบับร่าง',
      aiGuidance: '',
      watermarkEnabled: watermarkEnabled,
      platformApiValues: const {'YOUTUBE_SHORTS'},
      cover: cover,
    );

Future<void> _openDraft(
  WidgetTester tester,
  String id,
) async {
  await tester.tap(find.byKey(const ValueKey('uploader-open-drafts')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('publish-draft-$id')));
  await tester.pumpAndSettle();
  // The composer opens with a clip chosen, so it asks to keep that post.
  await leaveUnsavedPostIfAsked(tester);
}

Future<void> _completeYouTubeSettings(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final settings = find.byKey(
    const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'),
  );
  if (settings.evaluate().isEmpty) {
    final scrollable = _uploaderScroll;
    await tester.drag(scrollable, const Offset(0, 3000));
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 12 && settings.evaluate().isEmpty;
        attempt += 1) {
      await tester.drag(scrollable, const Offset(0, -260));
      await tester.pumpAndSettle();
    }
  }
  expect(settings, findsOneWidget);
  await tester.ensureVisible(settings);
  await tester.pumpAndSettle();
  await tester.tap(settings);
  await tester.pumpAndSettle();
  final editTitle = find.byKey(const ValueKey('uploader-youtube-title-edit'));
  if (editTitle.evaluate().isNotEmpty) {
    await tester.tap(editTitle);
    await tester.pumpAndSettle();
  }
  await tester.enterText(
    find.byKey(const ValueKey('uploader-youtube-title')),
    'YouTube draft test',
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  for (final key in const [
    ValueKey('uploader-youtube-made-for-kids-no'),
    ValueKey('uploader-youtube-synthetic-no'),
  ]) {
    final control = find.byKey(key);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
  final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
  await tester.tap(save);
  await tester.pumpAndSettle();
  // The summary names the privacy only; "· พร้อม" was dropped (owner
  // decision 2026-12-01). Every post is public (owner decision 2026-12-15).
  expect(
      find.descendant(
          of: find.byKey(
              const ValueKey('uploader-platform-row-YOUTUBE_SHORTS')),
          matching: find.text('สาธารณะ')),
      findsOneWidget);
  expect(find.text('ส่วนตัว · พร้อม'), findsNothing);
}

Future<void> _submitDraft(WidgetTester tester) async {
  await _completeYouTubeSettings(tester);
  await goToUploaderStep(tester, 3);
  final confirm = find.byKey(const ValueKey('publish-review-confirm'));
  expect(confirm, findsOneWidget);
  expect(
    tester.widget<FilledButton>(confirm).onPressed,
    isNotNull,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data)
        .whereType<String>()
        .join(' | '),
  );
  await tester.tap(confirm);
  await tester.pumpAndSettle();
}

Future<void> _prepareFreshSubmission(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final scrollable = _uploaderScroll;
  await tester.drag(scrollable, const Offset(0, 3000));
  await tester.pumpAndSettle();
  final selectAll = find.byKey(
    const ValueKey('uploader-select-all-platforms'),
  );
  for (var attempt = 0;
      attempt < 10 && selectAll.evaluate().isEmpty;
      attempt += 1) {
    await tester.drag(scrollable, const Offset(0, -260));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(selectAll);
  await tester.pumpAndSettle();
  await tester.tap(selectAll);
  await tester.pumpAndSettle();

  await goToUploaderStep(tester, 1);
  await tester.drag(scrollable, const Offset(0, 3000));
  await tester.pumpAndSettle();
  final caption = find.byKey(const ValueKey('uploader-caption-field'));
  for (var attempt = 0;
      attempt < 12 && caption.evaluate().isEmpty;
      attempt += 1) {
    await tester.drag(scrollable, const Offset(0, -260));
    await tester.pumpAndSettle();
  }
  expect(caption, findsOneWidget);
  await tester.ensureVisible(caption);
  await tester.pumpAndSettle();
  await tester.enterText(caption, 'โพสต์ที่บันทึกอัตโนมัติก่อนส่ง');
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'saves locally without connections, readiness, upload, queue, or quota',
    (tester) async {
      final video = _videoFixture();
      final store = _MemoryPublishDraftStore();
      var subscriptionCalls = 0;
      var readinessCalls = 0;
      var uploadCreateCalls = 0;
      var uploadCalls = 0;
      var postCalls = 0;

      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          loadConnections: () async => throw StateError('offline'),
          loadSubscription: () async {
            subscriptionCalls += 1;
            throw StateError('must not run');
          },
          checkReadiness: () async {
            readinessCalls += 1;
            throw StateError('must not run');
          },
          createUpload: (request) async {
            uploadCreateCalls += 1;
            throw StateError('must not run');
          },
          uploadVideo: (upload, file) async {
            uploadCalls += 1;
            throw StateError('must not run');
          },
          createPost: (request) async {
            postCalls += 1;
            throw StateError('must not run');
          },
          now: () => DateTime.utc(2026, 8, 11, 3),
        ),
      );
      await tester.pumpAndSettle();

      await _tapDraftButton(tester);

      expect(
        store.savedRequests,
        hasLength(1),
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((widget) => widget.data)
            .whereType<String>()
            .join(' | '),
      );
      expect(store.savedRequests.single.caption, isEmpty);
      expect(store.savedRequests.single.platformApiValues, isEmpty);
      expect(subscriptionCalls, 0);
      expect(readinessCalls, 0);
      expect(uploadCreateCalls, 0);
      expect(uploadCalls, 0);
      expect(postCalls, 0);
      expect(find.textContaining('บันทึกร่างในเครื่องแล้ว'), findsOneWidget);
      expect(find.textContaining('ไม่ใช้เครดิตโพสต์'), findsWidgets);
    },
  );

  testWidgets('uses the app-owned video copy for later draft updates',
      (tester) async {
    final video = _videoFixture();
    final persistentDirectory =
        Directory.systemTemp.createTempSync('publish-draft-persistent-');
    addTearDown(() {
      if (persistentDirectory.existsSync()) {
        persistentDirectory.deleteSync(recursive: true);
      }
    });
    final persistentVideo =
        File('${persistentDirectory.path}${Platform.pathSeparator}video.mp4')
          ..writeAsBytesSync(List<int>.filled(512, 2));
    final store = _MemoryPublishDraftStore(const [], persistentVideo);

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        now: () => DateTime.utc(2026, 8, 11, 3),
      ),
    );
    await tester.pumpAndSettle();

    await _tapDraftButton(tester);
    await _tapDraftButton(tester);

    expect(store.savedRequests, hasLength(2));
    expect(store.savedRequests.last.videoFile.path, persistentVideo.path);
  });

  testWidgets('opens, restores, updates, and deletes the same local draft',
      (tester) async {
    final video = _videoFixture();
    final draft = PublishDraft(
      version: publishDraftManifestVersion,
      id: 'draft-existing',
      ownerUserId: 'firebase-user-a',
      submissionRequestId: _testSubmissionRequestId('draft-existing'),
      createdAt: DateTime.utc(2026, 8, 11, 1),
      updatedAt: DateTime.utc(2026, 8, 11, 2),
      videoPath: video.path,
      videoName: 'clip.mp4',
      videoSizeBytes: video.lengthSync(),
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'แคปชั่นที่เก็บไว้',
      aiGuidance: 'ขายแบบเป็นกันเอง',
      watermarkEnabled: false,
      platformApiValues: const {'YOUTUBE_SHORTS'},
      scheduledAt: DateTime.utc(2026, 8, 12, 11, 30),
    );
    final store = _MemoryPublishDraftStore([draft]);

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        now: () => DateTime.utc(2026, 8, 11, 3),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('uploader-open-drafts')));
    await tester.pumpAndSettle();
    expect(find.text('ฉบับร่างในเครื่อง'), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('publish-draft-draft-existing')));
    await tester.pumpAndSettle();
    await leaveUnsavedPostIfAsked(tester);

    final captionFinder = find.byKey(const ValueKey('uploader-caption-field'));
    await goToUploaderStep(tester, 1);
    await tester.scrollUntilVisible(
      captionFinder,
      300,
      scrollable: _uploaderScroll,
    );
    await tester.pumpAndSettle();
    final caption = tester.widget<TextField>(captionFinder);
    expect(caption.controller!.text, 'แคปชั่นที่เก็บไว้');
    await _tapDraftButton(tester);
    expect(store.savedRequests.single.id, 'draft-existing');
    expect(
      store.savedRequests.single.platformApiValues,
      {'YOUTUBE_SHORTS'},
    );
    expect(
      store.savedRequests.single.createdAt,
      DateTime.utc(2026, 8, 11, 1),
    );

    await tester.drag(_uploaderScroll, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await openDraftsGrid(tester);
    await deleteDraftsFromGrid(tester, ['draft-existing']);

    expect(store.deletedIds, ['draft-existing']);
    expect(draftGridTile('draft-existing'), findsNothing);
    expect(find.byKey(const ValueKey('publish-drafts-empty')), findsOneWidget);
    expect(find.text('ยังไม่มีฉบับร่าง'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(draftsGridDeleteResultKey),
            matching: find.text('ลบฉบับร่างแล้ว')),
        findsOneWidget);

    await closeDraftsGrid(tester);
    await _tapDraftButton(tester);
    expect(store.savedRequests, hasLength(1));
    expect(find.textContaining('เลือกวิดีโอจากเครื่องก่อน'), findsOneWidget);
  });

  testWidgets('the drafts grid tells apart drafts that share a file name',
      (tester) async {
    final video = _videoFixture();
    final coverBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/Zb8AAAAASUVORK5CYII=');
    final coverFile =
        File('${video.parent.path}${Platform.pathSeparator}cover.png')
          ..writeAsBytesSync(coverBytes);
    final now = DateTime(2026, 8, 12, 20, 0);
    final earlier = DateTime(2026, 8, 11, 9, 5);
    final later = DateTime(2026, 8, 12, 18, 40);
    PublishDraft draft(String id, DateTime updatedAt,
            {String caption = '', PublishDraftCover? cover}) =>
        PublishDraft(
          version: publishDraftManifestVersion,
          id: id,
          ownerUserId: 'firebase-user-a',
          submissionRequestId: _testSubmissionRequestId(id),
          createdAt: updatedAt.toUtc(),
          updatedAt: updatedAt.toUtc(),
          videoPath: video.path,
          videoName: 'clip.mp4',
          videoSizeBytes: video.lengthSync(),
          caption: caption,
          aiGuidance: '',
          watermarkEnabled: false,
          platformApiValues: const {'YOUTUBE_SHORTS'},
          cover: cover,
        );
    final store = _MemoryPublishDraftStore([
      draft('draft-plain', earlier),
      draft('draft-covered', later,
          cover: PublishDraftCover(
              imagePath: coverFile.path,
              sizeBytes: coverBytes.length,
              design: const CoverDesign(),
              sourceKind: CoverSourceKind.videoFrame)),
      draft('draft-captioned', earlier, caption: 'ลดราคาวันนี้'),
    ]);

    await tester.pumpWidget(
        _app(video: video, draftStore: store, now: () => now));
    await tester.pumpAndSettle();
    await openDraftsGrid(tester);

    Finder inTile(String id, String text) => find.descendant(
        of: draftGridTile(id), matching: find.text(text));
    // Both captionless drafts share a camera file name, so the save time
    // names them, as on Home; the cover shows when one was saved. A tile
    // draws only its save time; the full name is its accessibility label.
    for (final id in ['draft-plain', 'draft-covered', 'draft-captioned']) {
      expect(inTile(id, 'clip.mp4'), findsNothing, reason: id);
      expect(draftGridTileLabel(tester, id), isNot(contains('clip.mp4')),
          reason: id);
    }
    expect(inTile('draft-plain', '11 ส.ค. 09:05'), findsOneWidget);
    expect(draftGridTileLabel(tester, 'draft-plain'),
        '11 ส.ค. 09:05, ฉบับร่าง, 11 ส.ค. 09:05');
    expect(inTile('draft-covered', 'วันนี้ 18:40'), findsOneWidget);
    expect(draftGridTileLabel(tester, 'draft-covered'),
        'วันนี้ 18:40, ฉบับร่าง, วันนี้ 18:40');
    expect(find.byKey(const ValueKey('publish-draft-cover-draft-covered')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('publish-draft-cover-draft-plain')),
        findsNothing);
    // A caption keeps naming its draft (in the label); the tile shows the
    // save time.
    expect(inTile('draft-captioned', '11 ส.ค. 09:05'), findsOneWidget);
    expect(inTile('draft-captioned', 'ลดราคาวันนี้'), findsNothing);
    expect(draftGridTileLabel(tester, 'draft-captioned'),
        'ลดราคาวันนี้, ฉบับร่าง, 11 ส.ค. 09:05');
    expect(tester.takeException(), isNull);
  });

  testWidgets('restored past schedule is blocked before any upload starts',
      (tester) async {
    final video = _videoFixture();
    final draft = PublishDraft(
      version: publishDraftManifestVersion,
      id: 'draft-past',
      ownerUserId: 'firebase-user-a',
      submissionRequestId: _testSubmissionRequestId('draft-past'),
      createdAt: DateTime.utc(2026, 8, 10),
      updatedAt: DateTime.utc(2026, 8, 10, 1),
      videoPath: video.path,
      videoName: 'clip.mp4',
      videoSizeBytes: video.lengthSync(),
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'พร้อมโพสต์แต่เวลาหมดอายุ',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {'YOUTUBE_SHORTS'},
      scheduledAt: DateTime.utc(2026, 8, 10, 2),
    );
    final store = _MemoryPublishDraftStore([draft]);
    var readinessCalls = 0;
    var uploadCalls = 0;

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        now: () => DateTime.utc(2026, 8, 11, 3),
        checkReadiness: () async => readinessCalls += 1,
        createUpload: (request) async {
          uploadCalls += 1;
          throw StateError('must not run');
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('uploader-open-drafts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-draft-draft-past')));
    await tester.pumpAndSettle();
    await leaveUnsavedPostIfAsked(tester);
    expect(find.textContaining('เวลาเดิมผ่านไปแล้ว'), findsOneWidget);
    await _completeYouTubeSettings(tester);
    await goToUploaderStep(tester, 3);

    final postButton =
        find.byKey(const ValueKey('uploader-sticky-post-button'));
    await tester.ensureVisible(postButton);
    await tester.pumpAndSettle();
    await tester.tap(postButton);
    await tester.pumpAndSettle();

    expect(readinessCalls, 0);
    expect(uploadCalls, 0);
    expect(find.textContaining('เลือกเวลาใหม่'), findsWidgets);
  });

  testWidgets('keeps the active draft when publishing fails', (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (_) async => const UploadResult(
          id: 'upload-1',
          videoS3Key: 'uploads/clip.mp4',
          storageProvider: 'mock',
        ),
        uploadVideo: (_, __) async {},
        createPost: (_) async => throw const ApiException(
          'Publishing unavailable',
          code: 'SOCIAL_PUBLISHING_UNAVAILABLE',
          statusCode: HttpStatus.serviceUnavailable,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);

    expect(store.deletedIds, isEmpty);
    expect(await store.loadDraft('draft-ready'), isNotNull);
  });

  testWidgets(
    'retries a transient network failure with the same submission request id',
    (tester) async {
      final video = _videoFixture();
      final store = _MemoryPublishDraftStore([_readyDraft(video)]);
      final requests = <CreatePostRequest>[];
      var uploadedCount = 0;

      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          loadSubscription: () async => _proSubscription,
          checkReadiness: () async {},
          createUpload: (_) async => const UploadResult(
            id: 'upload-retryable',
            videoS3Key: 'uploads/retryable.mp4',
            storageProvider: 'mock',
          ),
          uploadVideo: (_, __) async {
            uploadedCount++;
          },
          createPost: (request) async {
            requests.add(request);
            if (requests.length == 1) {
              throw const SocketException('response lost after commit');
            }
            return QueuedPostResult(
              id: 'post-after-retry',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await _openDraft(tester, 'draft-ready');
      await _submitDraft(tester);

      expect(
        find.byKey(const ValueKey('publish-flow-error')),
        findsOneWidget,
      );
      expect(find.text('เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่'), findsOneWidget);
      expect(find.byKey(const ValueKey('publish-flow-retry')), findsOneWidget);
      expect(requests, hasLength(1));
      expect(await store.loadDraft('draft-ready'), isNotNull);

      await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
      await tester.pumpAndSettle();

      expect(requests, hasLength(2));
      expect(requests[1].clientRequestId, requests[0].clientRequestId);
      expect(requests[1].mediaContentFingerprint,
          requests[0].mediaContentFingerprint);
      expect(requests[0].mediaContentFingerprint,
          matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(uploadedCount, 1);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(store.drafts, isEmpty);
    },
  );

  testWidgets('subscription failure keeps the draft and stops before upload',
      (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);
    var uploads = 0;
    var posts = 0;
    await tester.pumpWidget(_app(
      video: video,
      draftStore: store,
      loadSubscription: () async => throw const SocketException('quota offline'),
      checkReadiness: () async {},
      createUpload: (_) async {
        uploads++;
        throw StateError('must not upload without a fresh plan check');
      },
      createPost: (_) async {
        posts++;
        throw StateError('must not post without a fresh plan check');
      },
    ));
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);
    expect(uploads, 0);
    expect(posts, 0);
    expect(store.drafts.keys, contains('draft-ready'));
    expect(find.text(postCreditShortageMessage), findsNothing);
  });

  testWidgets(
    'retry after a lost response is not blocked by credits it already used',
    (tester) async {
      final video = _videoFixture();
      final store = _MemoryPublishDraftStore([_readyDraft(video)]);
      final requests = <CreatePostRequest>[];
      var uploadedCount = 0;

      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          // The first request was accepted and charged before its response
          // was lost, so the retry sees no credits left for a fresh post.
          loadSubscription: () async => SubscriptionStatusResult(
            userId: 'seller-pro',
            plan: 'PRO',
            status: 'ACTIVE',
            monthlyPostLimit: 250,
            usedPostsThisMonth: requests.isEmpty ? 249 : 250,
            remainingPostsThisMonth: requests.isEmpty ? 1 : 0,
            availablePostUnits: requests.isEmpty ? 1 : 0,
            phoneVerified: true,
            canSchedule: true,
            canUseAiCaptions: true,
            canUseAnalytics: false,
          ),
          checkReadiness: () async {},
          createUpload: (_) async => const UploadResult(
            id: 'upload-charged-retry',
            videoS3Key: 'uploads/charged-retry.mp4',
            storageProvider: 'mock',
          ),
          uploadVideo: (_, __) async {
            uploadedCount++;
          },
          createPost: (request) async {
            requests.add(request);
            if (requests.length == 1) {
              throw const SocketException('response lost after commit');
            }
            return QueuedPostResult(
              id: 'post-already-charged',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await _openDraft(tester, 'draft-ready');
      await _submitDraft(tester);
      expect(requests, hasLength(1));

      await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
      await tester.pumpAndSettle();

      expect(requests, hasLength(2));
      expect(requests[1].clientRequestId, requests[0].clientRequestId);
      expect(uploadedCount, 1);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(find.text(postCreditShortageMessage), findsNothing);
    },
  );

  testWidgets(
    'a deleted upload drops the saved receipt and the next send uploads again',
    (tester) async {
      final video = _videoFixture();
      final store = _MemoryPublishDraftStore([_readyDraft(video)]);
      final requests = <CreatePostRequest>[];
      var uploadCount = 0;

      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          loadSubscription: () async => _proSubscription,
          checkReadiness: () async {},
          createUpload: (_) async => UploadResult(
            id: 'upload-$uploadCount',
            videoS3Key: 'uploads/clip-$uploadCount.mp4',
            storageProvider: 'mock',
          ),
          uploadVideo: (_, __) async {
            uploadCount++;
          },
          createPost: (request) async {
            requests.add(request);
            if (requests.length == 1) {
              throw const SocketException('response lost');
            }
            if (requests.length == 2) {
              // The upload was kept past its storage time and deleted.
              throw const ApiException(
                'The uploaded clip file expired and was deleted. Upload the clip again.',
                code: uploadMediaExpiredCode,
                statusCode: HttpStatus.conflict,
              );
            }
            return QueuedPostResult(
              id: 'post-after-new-upload',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await _openDraft(tester, 'draft-ready');
      await _submitDraft(tester);
      expect(requests, hasLength(1));
      expect(store.drafts['draft-ready']!.uploadedMedia, isNotNull);

      // The retry sends the saved upload, which the server deleted.
      await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
      await tester.pumpAndSettle();
      expect(requests, hasLength(2));
      expect(requests[1].videoS3Key, requests[0].videoS3Key);
      expect(uploadCount, 1);
      expect(find.textContaining(uploadMediaExpiredMessage), findsWidgets);
      // Nothing was created, so the receipt goes and the draft stays.
      expect(store.drafts['draft-ready']!.uploadedMedia, isNull);
      expect(store.deletedIds, isEmpty);

      expect(find.byKey(const ValueKey('postdee-system-status-sheet')),
          findsOneWidget);
      await tester.tap(find.text('กลับไปตรวจสอบ'));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('uploader-recover-submission')),
          findsNothing);
      await goToUploaderStep(tester, 3);
      final confirm = find.byKey(const ValueKey('publish-review-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      // The clip is uploaded again from the phone under the same request ID.
      expect(requests, hasLength(3));
      expect(uploadCount, 2);
      expect(requests[2].videoS3Key, isNot(requests[0].videoS3Key));
      expect(requests[2].clientRequestId, requests[0].clientRequestId);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    },
  );

  testWidgets(
    'requires an explicit confirmation before starting a new publish attempt',
    (tester) async {
      final video = _videoFixture();
      final originalDraft = _readyDraft(video);
      final store = _MemoryPublishDraftStore([originalDraft]);
      var createUploadCalls = 0;
      var createPostCalls = 0;

      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          loadSubscription: () async => _proSubscription,
          checkReadiness: () async {},
          createUpload: (_) async {
            createUploadCalls += 1;
            return const UploadResult(
              id: 'upload-ambiguous',
              videoS3Key: 'uploads/ambiguous.mp4',
              storageProvider: 'mock',
            );
          },
          uploadVideo: (_, __) async {},
          createPost: (_) async {
            createPostCalls += 1;
            throw const ApiException(
              'The previous publish attempt failed',
              code: 'IDEMPOTENT_POST_FAILED',
              statusCode: HttpStatus.conflict,
            );
          },
          now: () => DateTime.utc(2026, 8, 11, 3),
        ),
      );
      await tester.pumpAndSettle();
      await _openDraft(tester, originalDraft.id);
      await _submitDraft(tester);

      expect(
        find.byKey(const ValueKey('postdee-system-status-sheet')),
        findsOneWidget,
      );
      await tester.tap(find.text('กลับไปตรวจสอบ'));
      await tester.pumpAndSettle();

      final startNewAttempt = find.byKey(
        const ValueKey('uploader-start-new-publish-attempt'),
      );
      final postAction = find.byKey(const ValueKey('publish-review-confirm'));
      expect(startNewAttempt, findsOneWidget);
      expect(tester.widget<FilledButton>(postAction).onPressed, isNull);
      expect(createUploadCalls, 1);
      expect(createPostCalls, 1);
      await tester.tap(postAction, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(createUploadCalls, 1);
      expect(createPostCalls, 1);
      expect(await store.loadDraft(originalDraft.id), isNotNull);
      expect(store.drafts, hasLength(1));

      await tester.ensureVisible(startNewAttempt);
      await tester.tap(startNewAttempt);
      await tester.pumpAndSettle();

      expect(find.textContaining('คลิปอาจขึ้นซ้ำ'), findsOneWidget);
      expect(store.drafts, hasLength(1));

      await tester.tap(
        find.byKey(const ValueKey('publish-new-attempt-confirm')),
      );
      await tester.pumpAndSettle();

      expect(store.drafts, hasLength(2));
      expect(await store.loadDraft(originalDraft.id), isNotNull);
      final newDraft = store.drafts.values.singleWhere(
        (draft) => draft.id != originalDraft.id,
      );
      expect(newDraft.submissionRequestId,
          isNot(originalDraft.submissionRequestId));
      expect(startNewAttempt, findsNothing);
      expect(tester.widget<FilledButton>(postAction).onPressed, isNotNull);
      expect(find.textContaining('เตรียมฉบับร่างสำหรับส่งอีกครั้งแล้ว'),
          findsOneWidget);
    },
  );

  testWidgets(
      'replacement video after a lost response keeps request ID and draft when the server rejects its changed media',
      (tester) async {
    final video = _videoFixture();
    final replacement = _videoFixture()
      ..writeAsBytesSync(List<int>.filled(512, 2));
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);
    final requests = <CreatePostRequest>[];
    await tester.pumpWidget(_app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        pickVideo: () async => PickedVideoFile(
            path: replacement.path,
            name: 'replacement.mp4',
            sizeBytes: replacement.lengthSync(),
            width: 1080,
            height: 1920),
        createUpload: (_) async => UploadResult(
            id: 'u${requests.length}',
            videoS3Key: 'uploads/clip-${requests.length}.mp4',
            storageProvider: 'mock'),
        uploadVideo: (_, __) async {},
        createPost: (request) async {
          requests.add(request);
          if (requests.length == 1) {
            throw const SocketException('response lost after commit');
          }
          throw const ApiException('Changed media',
              code: 'IDEMPOTENCY_KEY_REUSED', statusCode: 409);
        }));
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);
    await tester
        .tap(find.byKey(const ValueKey('publish-flow-back-after-error')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('กลับไปตรวจสอบ'));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 0);
    await tester.drag(_uploaderScroll, const Offset(0, 3000));
    await tester.pumpAndSettle();
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await tester.scrollUntilVisible(picker, 300, scrollable: _uploaderScroll);
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    final reviewProgress = find.byKey(const ValueKey('uploader-progress-3'));
    await tester.ensureVisible(reviewProgress);
    await tester.tap(reviewProgress);
    await tester.pumpAndSettle();
    // A replacement clip needs fresh content declarations: review opens
    // YouTube's settings; closing them unsaved shows the channel's notice.
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('uploader-platform-settings-cancel')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey(
            'uploader-platform-validation-YOUTUBE_SHORTS')),
        findsOneWidget,
        reason: 'A replacement clip needs fresh content declarations');
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    expect(confirm, findsNothing);
    expect(requests, hasLength(1));
    await _completeYouTubeSettings(tester);
    await goToUploaderStep(tester, 3);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(requests[1].clientRequestId, requests[0].clientRequestId);
    expect(requests[1].mediaContentFingerprint,
        isNot(requests[0].mediaContentFingerprint));
    expect(requests[1].videoS3Key, isNot(requests[0].videoS3Key));
    expect(store.deletedIds, isEmpty);
    expect(store.drafts['draft-ready']!.videoPath, replacement.path);
    expect(find.byKey(const ValueKey('postdee-system-status-sheet')),
        findsOneWidget);
  });

  testWidgets('deletes the active draft only after a post enters the queue',
      (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (_) async => const UploadResult(
          id: 'upload-1',
          videoS3Key: 'uploads/clip.mp4',
          storageProvider: 'mock',
        ),
        uploadVideo: (_, __) async {},
        createPost: (request) async => QueuedPostResult(
          id: 'post-1',
          videoS3Key: request.videoS3Key,
          platforms: request.platforms,
          status: 'QUEUED',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);

    expect(store.deletedIds, ['draft-ready']);
    expect(await store.loadDraft('draft-ready'), isNull);
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
  });

  testWidgets('keeps the sent post\'s still from the clip on the phone',
      (tester) async {
    final previous = PostThumbnailStore.instance;
    addTearDown(() => PostThumbnailStore.instance = previous);
    final maker = FakePostThumbnailMaker();
    final thumbnails = enabledThumbnailStore(maker: maker);
    PostThumbnailStore.instance = thumbnails;
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (_) async => const UploadResult(
          id: 'upload-1',
          videoS3Key: 'uploads/clip.mp4',
          storageProvider: 'mock',
        ),
        uploadVideo: (_, __) async {},
        createPost: (request) async => QueuedPostResult(
          id: 'post-1',
          videoS3Key: request.videoS3Key,
          platforms: request.platforms,
          status: 'QUEUED',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);

    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    expect(maker.local, hasLength(1));
    expect(maker.local.single.$1, endsWith('.mp4'));
    expect(maker.local.single.$2, isNull);
    expect(thumbnails.peek('video:uploads/clip.mp4@auto'), tinyStill);
    expect(maker.remote, isEmpty);
  });

  testWidgets('reports real publishing milestones to the progress screen',
      (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);
    final readiness = Completer<void>();
    final subscription = Completer<SubscriptionStatusResult>();
    final uploadCreated = Completer<UploadResult>();
    final videoUploaded = Completer<void>();
    final postCreated = Completer<QueuedPostResult>();
    final screenCalls = <bool>[];
    final previousSetter = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (keepOn) async => screenCalls.add(keepOn);
    addTearDown(() {
      PostDeeScreenAwake.setter = previousSetter;
      PostDeeScreenAwake.resetHoldsForTest();
    });

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () => subscription.future,
        checkReadiness: () => readiness.future,
        createUpload: (_) => uploadCreated.future,
        uploadVideo: (_, __) => videoUploaded.future,
        createPost: (_) => postCreated.future,
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _completeYouTubeSettings(tester);

    await goToUploaderStep(tester, 3);

    final postButton = find.byKey(
      const ValueKey('uploader-sticky-post-button'),
    );
    await tester.ensureVisible(postButton);
    await tester.tap(postButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('กำลังตรวจความพร้อม'), findsOneWidget);
    expect(find.text('7%'), findsOneWidget);
    // The screen stays on from the moment the send starts.
    expect(screenCalls, [true]);

    readiness.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('กำลังตรวจสอบแพ็กเกจ'), findsOneWidget);
    expect(find.text('9%'), findsOneWidget);

    subscription.complete(_proSubscription);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    // Nothing to render here, so the upload starts its own share at once,
    // moved by bytes and labelled so.
    expect(find.text('กำลังอัปโหลดวิดีโอ'), findsOneWidget);
    expect(find.text('45%'), findsOneWidget);
    expect(find.text('อัปโหลดแล้ว 0.0 KB จาก 0.5 KB'), findsOneWidget);

    uploadCreated.complete(
      const UploadResult(
        id: 'upload-progress',
        videoS3Key: 'uploads/progress.mp4',
        storageProvider: 'mock',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    videoUploaded.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('กำลังสร้างโพสต์'), findsOneWidget);
    expect(find.text('93%'), findsOneWidget);
    expect(screenCalls, [true]);

    postCreated.complete(
      const QueuedPostResult(
        id: 'post-progress',
        videoS3Key: 'uploads/progress.mp4',
        platforms: ['YOUTUBE_SHORTS'],
        status: 'QUEUED',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    // The send is over, so the screen may sleep again.
    expect(screenCalls, [true, false]);
    expect(PostDeeScreenAwake.activeHolds, 0);
  });

  testWidgets('a failed send lets the screen sleep again', (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);
    final screenCalls = <bool>[];
    final previousSetter = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (keepOn) async => screenCalls.add(keepOn);
    addTearDown(() {
      PostDeeScreenAwake.setter = previousSetter;
      PostDeeScreenAwake.resetHoldsForTest();
    });

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (_) async => const UploadResult(
          id: 'upload-failed',
          videoS3Key: 'uploads/failed.mp4',
          storageProvider: 'mock',
        ),
        uploadVideo: (_, __) async =>
            throw const ApiException('Storage unavailable', statusCode: 400),
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);

    expect(screenCalls, [true, false]);
    expect(PostDeeScreenAwake.activeHolds, 0);
    expect(store.drafts, contains('draft-ready'));
  });

  for (final status in ['FAILED', 'UNKNOWN_REMOTE_STATE']) {
  testWidgets('server $status retains the draft without acceptance notification',
      (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);
    final accepted = <QueuedPostResult>[];

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (_) async => const UploadResult(
          id: 'upload-unknown',
          videoS3Key: 'uploads/unknown.mp4',
          storageProvider: 'mock',
        ),
        uploadVideo: (_, __) async {},
        createPost: (request) async => QueuedPostResult(
          id: 'post-unknown',
          videoS3Key: request.videoS3Key,
          platforms: request.platforms,
          status: status,
        ),
        onPostAccepted: accepted.add,
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _submitDraft(tester);

    expect(store.deletedIds, isEmpty);
    expect(await store.loadDraft('draft-ready'), isNotNull);
    expect(find.byKey(const ValueKey('publish-flow-done')),
        status == 'FAILED' ? findsOneWidget : findsNothing);
    expect(accepted, isEmpty);
  });
  }

  testWidgets(
      'stops before readiness and upload when automatic draft save fails',
      (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore(
      const [],
      null,
      const FileSystemException('disk unavailable'),
    );
    var readinessCalls = 0;
    var createUploadCalls = 0;
    var createPostCalls = 0;

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async => readinessCalls += 1,
        createUpload: (_) async {
          createUploadCalls += 1;
          throw StateError('must not run');
        },
        createPost: (_) async {
          createPostCalls += 1;
          throw StateError('must not run');
        },
      ),
    );
    await tester.pumpAndSettle();
    await _prepareFreshSubmission(tester);
    await _submitDraft(tester);

    expect(readinessCalls, 0);
    expect(createUploadCalls, 0);
    expect(createPostCalls, 0);
  });

  testWidgets(
    'reuses the persisted request id after a lost response and app restart',
    (tester) async {
      final video = _videoFixture();
      final store = _MemoryPublishDraftStore();
      final requests = <CreatePostRequest>[];
      var uploadNumber = 0;

      Future<UploadResult> createUpload(CreateUploadRequest request) async {
        uploadNumber += 1;
        return UploadResult(
          id: 'upload-$uploadNumber',
          videoS3Key: 'uploads/retry-$uploadNumber.mp4',
          storageProvider: 'mock',
        );
      }

      Future<QueuedPostResult> firstCreatePost(
        CreatePostRequest request,
      ) async {
        requests.add(request);
        throw const SocketException('response lost after commit');
      }

      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          loadSubscription: () async => _proSubscription,
          checkReadiness: () async {},
          createUpload: createUpload,
          uploadVideo: (_, __) async {},
          createPost: firstCreatePost,
        ),
      );
      await tester.pumpAndSettle();
      await _prepareFreshSubmission(tester);
      await _submitDraft(tester);

      expect(requests, hasLength(1));
      expect(store.drafts, hasLength(1));
      final persistedDraft = store.drafts.values.single;
      expect(
          requests.single.clientRequestId, persistedDraft.submissionRequestId);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _app(
          video: video,
          draftStore: store,
          loadSubscription: () async => _proSubscription,
          checkReadiness: () async {},
          createUpload: createUpload,
          uploadVideo: (_, __) async {},
          createPost: (request) async {
            requests.add(request);
            return QueuedPostResult(
              id: 'post-1',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await _openDraft(tester, persistedDraft.id);
      await _submitDraft(tester);

      expect(requests, hasLength(2));
      expect(requests[1].clientRequestId, requests[0].clientRequestId);
      expect(requests[1].videoS3Key, requests[0].videoS3Key);
      expect(uploadNumber, 1);
      expect(store.drafts, isEmpty);
    },
  );
  testWidgets('Cancel during the upload sends no post and keeps the draft',
      (tester) async {
    final video = _videoFixture();
    final store = _MemoryPublishDraftStore([_readyDraft(video)]);
    final videoUploaded = Completer<void>();
    final postRequests = <CreatePostRequest>[];
    var uploads = 0;

    await tester.pumpWidget(
      _app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (_) async => const UploadResult(
          id: 'upload-cancel',
          videoS3Key: 'uploads/cancel.mp4',
          storageProvider: 'mock',
        ),
        uploadVideo: (_, __) {
          uploads++;
          return videoUploaded.future;
        },
        createPost: (request) async {
          postRequests.add(request);
          return QueuedPostResult(
            id: 'post-after-cancel',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED',
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await _openDraft(tester, 'draft-ready');
    await _completeYouTubeSettings(tester);
    await goToUploaderStep(tester, 3);

    final postButton = find.byKey(
      const ValueKey('uploader-sticky-post-button'),
    );
    await tester.ensureVisible(postButton);
    await tester.tap(postButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var attempt = 0;
        attempt < 40 && find.text('กำลังอัปโหลดวิดีโอ').evaluate().isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('กำลังอัปโหลดวิดีโอ'), findsOneWidget);
    expect(uploads, 1);

    final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
    await tester.tap(find.byKey(const ValueKey('publish-flow-cancel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(
        find.descendant(of: sheet, matching: find.text('ยกเลิกการส่ง')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('กำลังยกเลิก…'), findsOneWidget);

    videoUploaded.complete();
    await tester.pumpAndSettle();

    expect(postRequests, isEmpty, reason: 'No post request after Cancel.');
    expect(find.byKey(const ValueKey('publish-flow-posting')), findsNothing);
    expect(find.text('ยกเลิกการส่งแล้ว ฉบับร่างยังอยู่ในเครื่อง'), findsOneWidget);
    expect(sheet, findsNothing, reason: 'A cancel is not an upload error.');
    expect(store.deletedIds, isEmpty);
    expect(await store.loadDraft('draft-ready'), isNotNull);

    // The form is free again, and the next send goes through normally.
    await tester.ensureVisible(postButton);
    await tester.pumpAndSettle();
    await tester.tap(postButton);
    await tester.pumpAndSettle();

    expect(postRequests, hasLength(1));
    expect(postRequests.single.clientRequestId,
        _testSubmissionRequestId('draft-ready'));
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    expect(store.deletedIds, ['draft-ready']);
  });

  group('upload receipt written in place', () {
    /// Sends the ready draft once and returns its post request.
    Future<CreatePostRequest> sendReadyDraft(
      WidgetTester tester,
      _MemoryPublishDraftStore store,
      File video) async {
      final posts = <CreatePostRequest>[];
      var uploads = 0;
      await tester.pumpWidget(_app(
        video: video,
        draftStore: store,
        loadSubscription: () async => _proSubscription,
        checkReadiness: () async {},
        createUpload: (request) async {
          uploads++;
          return UploadResult(
            id: 'upload-$uploads',
            videoS3Key: 'uploads/$uploads-${request.fileName}',
            storageProvider: 'mock',
          );
        },
        uploadVideo: (_, __) async {},
        createPost: (request) async {
          posts.add(request);
          return QueuedPostResult(
            id: 'post-1',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            status: 'QUEUED',
          );
        },
        now: () => DateTime.utc(2026, 8, 11, 3),
      ));
      await tester.pumpAndSettle();
      await _openDraft(tester, 'draft-ready');
      await _submitDraft(tester);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(posts, hasLength(1));
      expect(store.deletedIds, ['draft-ready']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      return posts.single;
    }

    /// Only the receipt and the time may differ from the send's first save.
    void expectReceiptOnly(
        PublishDraftSaveRequest receipt, PublishDraftSaveRequest first) {
      expect(first.uploadedMedia, isNull);
      expect(receipt.uploadedMedia, isNotNull);
      expect(receipt.uploadedMedia!.mediaContentFingerprint,
          testPublishMediaFingerprint(first));
      expect(receipt.id, first.id);
      expect(receipt.createdAt, first.createdAt);
      expect(receipt.videoFile.path, first.videoFile.path);
      expect(receipt.moveVideoFile, isFalse);
      expect(receipt.videoName, first.videoName);
      expect(receipt.caption, first.caption);
      expect(receipt.aiGuidance, first.aiGuidance);
      expect(receipt.captionLanguage, first.captionLanguage);
      expect(receipt.watermarkEnabled, first.watermarkEnabled);
      expect(receipt.platformApiValues, first.platformApiValues);
      expect(receipt.platformSettings.toDraftJson(),
          first.platformSettings.toDraftJson());
      expect(receipt.scheduledAt, first.scheduledAt);
      expect(receipt.coverImageFile?.path, first.coverImageFile?.path);
      expect(receipt.coverDesign?.coverFrameTimeMs,
          first.coverDesign?.coverFrameTimeMs);
    }

    testWidgets(
        'a send saves the draft once in full and writes the receipt in '
        'place, posting what two full saves posted', (tester) async {
      final video = _videoFixture();
      // A store without the in-place update keeps the full receipt save.
      final fullSaves = _MemoryPublishDraftStore([_readyDraft(video)]);
      final viaFullSaves = await sendReadyDraft(tester, fullSaves, video);
      expect(fullSaves.savedRequests, hasLength(2));

      final store = _ReceiptInPlaceStore([_readyDraft(video)]);
      final post = await sendReadyDraft(tester, store, video);

      expect(store.savedRequests, hasLength(1));
      expect(store.receiptUpdates, hasLength(1));
      expect(jsonEncode(post.toJson()), jsonEncode(viaFullSaves.toJson()));
      final receipt = store.receiptUpdates.single;
      expectReceiptOnly(receipt, store.savedRequests.single);
      expect(receipt.uploadedMedia!.videoS3Key, post.videoS3Key);
      expect(receipt.uploadedMedia!.mediaContentFingerprint,
          post.mediaContentFingerprint);
    });

    testWidgets(
        'a send with a cover writes the receipt in place with the draft '
        'cover file; a declined update falls back to the full save',
        (tester) async {
      final video = _videoFixture();
      final coverFile =
          File('${video.parent.path}${Platform.pathSeparator}cover.jpg')
            ..writeAsBytesSync([5, 6, 7, 8]);
      final cover = PublishDraftCover(
        imagePath: coverFile.path,
        sizeBytes: 4,
        design: const CoverDesign(coverFrameTimeMs: 1400),
        durationMs: 8000,
        sourceKind: CoverSourceKind.videoFrame,
      );
      final declining =
          _ReceiptInPlaceStore([_readyDraft(video, cover: cover)])
            ..declineReceipts = true;
      final viaFullSaves = await sendReadyDraft(tester, declining, video);
      expect(declining.receiptRequests, hasLength(1));
      expect(declining.receiptUpdates, isEmpty);
      expect(declining.savedRequests, hasLength(2));
      expect(declining.savedRequests.last.uploadedMedia!.coverImageS3Key,
          viaFullSaves.coverImageS3Key);

      final store = _ReceiptInPlaceStore([_readyDraft(video, cover: cover)]);
      final post = await sendReadyDraft(tester, store, video);

      expect(store.savedRequests, hasLength(1));
      expect(store.receiptUpdates, hasLength(1));
      expect(jsonEncode(post.toJson()), jsonEncode(viaFullSaves.toJson()));
      expect(post.coverImageS3Key, isNotNull);
      expect(post.coverFrameTimeMs, 1400);
      final receipt = store.receiptUpdates.single;
      expectReceiptOnly(receipt, store.savedRequests.single);
      expect(receipt.coverImageFile!.path, coverFile.path);
      expect(receipt.uploadedMedia!.coverImageS3Key, post.coverImageS3Key);
    });

    testWidgets(
        'an old draft saved with the retired watermark on sends the original '
        'clip', (tester) async {
      final video = _videoFixture();
      final plain = _ReceiptInPlaceStore([_readyDraft(video)]);
      final plainPost = await sendReadyDraft(tester, plain, video);
      final store =
          _ReceiptInPlaceStore([_readyDraft(video, watermarkEnabled: true)]);
      final post = await sendReadyDraft(tester, store, video);

      // The same post and the same original clip. Only the media
      // fingerprint differs: the draft keeps its own flag (audit 2026-12-03,
      // ต4), so an upload receipt an earlier build bound to it still matches.
      Map<String, Object?> withoutFingerprint(CreatePostRequest request) =>
          request.toJson()..remove('mediaContentFingerprint');
      expect(jsonEncode(withoutFingerprint(post)),
          jsonEncode(withoutFingerprint(plainPost)));
      expect(store.savedRequests, hasLength(1));
      expect(store.savedRequests.single.watermarkEnabled, isTrue);
      expect(post.mediaContentFingerprint,
          testPublishMediaFingerprint(store.savedRequests.single));
      expect(store.receiptUpdates, hasLength(1));
      final receipt = store.receiptUpdates.single;
      expectReceiptOnly(receipt, store.savedRequests.single);
      expect(receipt.videoFile.path, video.path);
    });

    testWidgets(
        'after a lost response and a restart, the receipt written in place '
        'is reused without uploading again', (tester) async {
      final video = _videoFixture();
      final store = _ReceiptInPlaceStore([_readyDraft(video)]);
      final requests = <CreatePostRequest>[];
      var uploads = 0;
      Widget app(
              Future<QueuedPostResult> Function(CreatePostRequest) createPost) =>
          _app(
            video: video,
            draftStore: store,
            loadSubscription: () async => _proSubscription,
            checkReadiness: () async {},
            createUpload: (_) async {
              uploads++;
              return UploadResult(
                id: 'upload-$uploads',
                videoS3Key: 'uploads/lost-$uploads.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideo: (_, __) async {},
            createPost: createPost,
          );

      await tester.pumpWidget(app((request) async {
        requests.add(request);
        throw const SocketException('response lost after commit');
      }));
      await tester.pumpAndSettle();
      await _openDraft(tester, 'draft-ready');
      await _submitDraft(tester);

      expect(requests, hasLength(1));
      expect(store.savedRequests, hasLength(1));
      expect(store.receiptUpdates, hasLength(1));
      expect(store.drafts['draft-ready']!.uploadedMedia!.videoS3Key,
          'uploads/lost-1.mp4');

      // The app restarts: a new screen reads the draft and its receipt.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(app((request) async {
        requests.add(request);
        return QueuedPostResult(
          id: 'post-1',
          videoS3Key: request.videoS3Key,
          platforms: request.platforms,
          status: 'QUEUED',
        );
      }));
      await tester.pumpAndSettle();
      await _openDraft(tester, 'draft-ready');
      await _submitDraft(tester);

      expect(requests, hasLength(2));
      expect(requests[1].clientRequestId, requests[0].clientRequestId);
      expect(requests[1].videoS3Key, requests[0].videoS3Key);
      expect(requests[1].mediaContentFingerprint,
          requests[0].mediaContentFingerprint);
      expect(uploads, 1);
      // The saved upload is reused, so no receipt is saved again.
      expect(store.receiptRequests, hasLength(1));
      expect(store.savedRequests, hasLength(2));
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(store.drafts, isEmpty);
    });
  });
}
