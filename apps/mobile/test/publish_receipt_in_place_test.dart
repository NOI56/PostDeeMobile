import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';

// A send saves its draft in full first, then saves the upload receipt once
// the files are uploaded. The receipt is written in place only when that
// gives exactly the draft a second full save would give, so the clip is not
// copied and hashed a second time.

const _owner = 'firebase-user-a';
const _draftId = 'draft-1';
const _settings = PlatformPublishSettings(
  youtubeTitle: 'คลิปโปรวันนี้',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
  facebookPublishMode: FacebookPublishMode.publish,
);
const _media = PublishMediaMetadata(
  durationSeconds: 12.5,
  width: 1080,
  height: 1920,
  sizeBytes: 4096,
  hasAudio: true,
  videoCodec: 'h264',
  audioCodec: 'aac',
  fps: 30,
  sampleRate: 48000,
  channels: 2,
  container: 'mov,mp4,m4a,3gp,3g2,mj2',
);

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('postdee-receipt-in-place-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<File> fixture(String name, List<int> bytes) async {
    final file = File('${root.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  FilePublishDraftStore storeFor(
    String folder, {
    Future<void> Function()? beforePromotion,
  }) =>
      FilePublishDraftStore(
        rootDirectory: Directory('${root.path}/$folder/$_owner'),
        ownerRootBoundary: Directory('${root.path}/$folder'),
        ownerUserId: _owner,
        beforePromotion: beforePromotion,
      );

  String draftPath(String folder, [String name = '']) =>
      '${root.path}/$folder/$_owner/$_draftId$name';
  File manifestFile(String folder) =>
      File(draftPath(folder, '/manifest.json'));

  /// The first save of a send: the picked clip and cover files.
  PublishDraftSaveRequest firstSave({
    required File video,
    File? cover,
    File? coverSource,
    Set<String> platforms = const {'TIKTOK', 'YOUTUBE_SHORTS'},
    bool watermarkEnabled = false,
    PublishDraftUploadedMedia? uploadedMedia,
  }) =>
      PublishDraftSaveRequest(
        id: _draftId,
        createdAt: DateTime.utc(2026, 11, 28, 1),
        updatedAt: DateTime.utc(2026, 11, 28, 2),
        videoFile: video,
        videoName: 'seller-clip.mp4',
        videoSizeBytes: video.lengthSync(),
        videoWidth: 1080,
        videoHeight: 1920,
        caption: 'โปรวันนี้ ลดทั้งร้าน',
        captionNeedsReview: true,
        aiGuidance: 'โทนสนุก',
        captionLanguage: 'th',
        watermarkEnabled: watermarkEnabled,
        platformApiValues: platforms,
        platformSettings: _settings,
        scheduledAt: DateTime.utc(2026, 11, 29, 11, 30),
        coverImageFile: cover,
        coverDesign:
            cover == null ? null : const CoverDesign(coverFrameTimeMs: 1400),
        coverDurationMs: cover == null ? null : 8000,
        coverSourceKind: coverSource == null
            ? CoverSourceKind.videoFrame
            : CoverSourceKind.galleryImage,
        coverSourceImageFile: coverSource,
        coverSourceImageName: coverSource == null ? null : 'custom-cover.png',
        uploadedMedia: uploadedMedia,
      );

  /// What the send's receipt step asks for, as the upload screen builds it:
  /// the saved draft's own files and fields, a later time and the receipt.
  PublishDraftSaveRequest receiptSave(
    PublishDraft saved,
    PublishDraftUploadedMedia? receipt, {
    String? caption,
    bool? watermarkEnabled,
    File? videoFile,
    File? coverImageFile,
    bool moveVideoFile = false,
    DateTime? updatedAt,
  }) {
    final cover = saved.cover;
    return PublishDraftSaveRequest(
      id: saved.id,
      createdAt: saved.createdAt,
      updatedAt: updatedAt ?? DateTime.utc(2026, 11, 28, 3),
      videoFile: videoFile ?? File(saved.videoPath),
      moveVideoFile: moveVideoFile,
      videoName: saved.videoName,
      videoSizeBytes: saved.videoSizeBytes,
      videoWidth: saved.videoWidth,
      videoHeight: saved.videoHeight,
      caption: caption ?? saved.caption,
      captionNeedsReview: saved.captionNeedsReview,
      aiGuidance: saved.aiGuidance,
      captionLanguage: saved.captionLanguage,
      watermarkEnabled: watermarkEnabled ?? saved.watermarkEnabled,
      platformApiValues: saved.platformApiValues,
      platformSettings: saved.platformSettings,
      scheduledAt: saved.scheduledAt,
      platformSchedulePlan: saved.platformSchedulePlan,
      channelTrimPlan: saved.channelTrimPlan,
      coverImageFile:
          coverImageFile ?? (cover == null ? null : File(cover.imagePath)),
      coverDesign: cover?.design,
      coverDurationMs: cover?.durationMs,
      coverSourceKind: cover?.sourceKind ?? CoverSourceKind.videoFrame,
      coverSourceImageFile: cover?.sourceImagePath == null
          ? null
          : File(cover!.sourceImagePath!),
      coverSourceImageName: cover?.sourceImageName,
      uploadedMedia: receipt,
      clipGroupId: saved.clipGroupId,
      isClipGroupSource: saved.isClipGroupSource,
    );
  }

  /// A receipt with every field the whole-clip send writes.
  PublishDraftUploadedMedia receiptFor(
    PublishDraft saved, {
    bool withCover = true,
    double videoDurationSeconds = 12.5,
  }) =>
      PublishDraftUploadedMedia(
        mediaContentFingerprint: saved.mediaContentFingerprint!,
        videoS3Key: 'uploads/$_owner/tiktok.mp4',
        coverImageS3Key: withCover ? 'uploads/$_owner/cover.jpg' : null,
        videoPreparationPolicy: 'tiktok-cfr30-h264-aac-v1',
        videoDurationSeconds: videoDurationSeconds,
        videoMetadata: _media,
        platformVideoS3Keys: const {
          'YOUTUBE_SHORTS': 'uploads/$_owner/youtube.mp4',
        },
        platformVideoMetadata: const {'uploads/$_owner/youtube.mp4': _media},
      );

  void expectNothingStaged(String folder) {
    expect(Directory(draftPath(folder, '.next')).existsSync(), isFalse);
    expect(Directory(draftPath(folder, '.backup')).existsSync(), isFalse);
    expect(File(draftPath(folder, '/manifest.json.update')).existsSync(),
        isFalse);
  }

  final scenarios = <({
    String name,
    Set<String> platforms,
    bool cover,
    bool coverSource,
    bool watermark,
  })>[
    (
      name: 'no cover',
      platforms: {'TIKTOK', 'YOUTUBE_SHORTS'},
      cover: false,
      coverSource: false,
      watermark: false,
    ),
    (
      name: 'a cover on TikTok and YouTube',
      platforms: {'TIKTOK', 'YOUTUBE_SHORTS'},
      cover: true,
      coverSource: false,
      watermark: false,
    ),
    (
      name: 'an imported cover on Instagram and Facebook',
      platforms: {'INSTAGRAM_REELS', 'FACEBOOK_REELS'},
      cover: true,
      coverSource: true,
      watermark: false,
    ),
    (
      name: 'the watermark on',
      platforms: {'YOUTUBE_SHORTS'},
      cover: true,
      coverSource: false,
      watermark: true,
    ),
  ];

  for (final s in scenarios) {
    test(
        'with ${s.name}, writes the receipt in place: same manifest and '
        'files as a full save, media untouched', () async {
      final video =
          await fixture('pick.mp4', List.generate(4096, (i) => i % 251));
      final cover = s.cover ? await fixture('cover.jpg', [5, 6, 7, 8]) : null;
      final source =
          s.coverSource ? await fixture('source.png', [9, 10, 11]) : null;
      var promotions = 0;
      final inPlace =
          storeFor('in-place', beforePromotion: () async => promotions++);
      final fullSave = storeFor('full-save');
      PublishDraftSaveRequest first() => firstSave(
          video: video,
          cover: cover,
          coverSource: source,
          platforms: s.platforms,
          watermarkEnabled: s.watermark);
      final savedA = await inPlace.saveDraft(first());
      final savedB = await fullSave.saveDraft(first());
      expect(savedA.mediaContentFingerprint, savedB.mediaContentFingerprint);
      expect(promotions, 1);
      final receipt = receiptFor(savedA, withCover: s.cover);
      final media = [
        savedA.videoPath,
        if (savedA.cover != null) savedA.cover!.imagePath,
        if (savedA.cover?.sourceImagePath != null)
          savedA.cover!.sourceImagePath!,
      ];
      expect(media, hasLength(1 + (s.cover ? 1 : 0) + (s.coverSource ? 1 : 0)));
      final before = {
        for (final path in media)
          path: (File(path).statSync(), File(path).readAsBytesSync()),
      };

      final updated =
          await inPlace.updateUploadReceipt(receiptSave(savedA, receipt));
      final full = await fullSave.saveDraft(receiptSave(savedB, receipt));

      expect(updated, isNotNull);
      // No staged draft was built: nothing was copied or hashed again.
      expect(promotions, 1);
      expectNothingStaged('in-place');
      for (final path in media) {
        final stat = File(path).statSync();
        expect(stat.size, before[path]!.$1.size);
        expect(stat.modified, before[path]!.$1.modified);
        expect(File(path).readAsBytesSync(), before[path]!.$2);
      }

      // The manifest is the one a full save writes, byte for byte, and every
      // parsed field matches (the same updatedAt was asked for both).
      final inPlaceText = manifestFile('in-place').readAsStringSync();
      final fullText = manifestFile('full-save').readAsStringSync();
      expect(jsonDecode(inPlaceText), jsonDecode(fullText));
      expect(inPlaceText, fullText);
      expect((jsonDecode(inPlaceText) as Map)['uploadedMedia'], isNotNull);

      // The full save rewrote the same media bytes.
      expect(File(updated!.videoPath).readAsBytesSync(),
          File(full.videoPath).readAsBytesSync());
      expect(File(updated.videoPath).readAsBytesSync(), before[media.first]!.$2);
      if (s.cover) {
        expect(File(updated.cover!.imagePath).readAsBytesSync(),
            File(full.cover!.imagePath).readAsBytesSync());
        expect(updated.cover!.sizeBytes, full.cover!.sizeBytes);
      }
      if (s.coverSource) {
        expect(File(updated.cover!.sourceImagePath!).readAsBytesSync(),
            File(full.cover!.sourceImagePath!).readAsBytesSync());
      }

      // What the send checks next holds on the returned draft and on a
      // fresh read, as it does after a full save.
      for (final draft in [
        updated,
        (await storeFor('in-place').loadDraft(_draftId))!,
      ]) {
        expect(draft.uploadedMedia!.mediaContentFingerprint,
            savedA.mediaContentFingerprint);
        expect(draft.uploadedMedia!.platformVideoS3Keys,
            receipt.platformVideoS3Keys);
        expect(draft.uploadedMedia!.videoS3Key, full.uploadedMedia!.videoS3Key);
        expect(draft.uploadedMedia!.coverImageS3Key,
            full.uploadedMedia!.coverImageS3Key);
        expect(draft.uploadedMedia!.videoDurationSeconds, 12.5);
        expect(draft.mediaContentFingerprint, full.mediaContentFingerprint);
        expect(draft.submissionRequestId, full.submissionRequestId);
        expect(draft.updatedAt, DateTime.utc(2026, 11, 28, 3));
        expect(draft.videoPath, savedA.videoPath);
        expect(draft.cover?.imagePath, savedA.cover?.imagePath);
      }
    });
  }

  group('leaves the receipt to a full save', () {
    Future<
        ({
          FilePublishDraftStore store,
          PublishDraft saved,
          File video,
          int Function() promotions,
        })> sentDraft() async {
      final video =
          await fixture('pick.mp4', List.generate(2048, (i) => i % 241));
      final cover = await fixture('cover.jpg', [5, 6, 7, 8]);
      var promotions = 0;
      final store =
          storeFor('drafts', beforePromotion: () async => promotions++);
      final saved = await store.saveDraft(firstSave(video: video, cover: cover));
      return (
        store: store,
        saved: saved,
        video: video,
        promotions: () => promotions,
      );
    }

    final cases = <String,
        Future<PublishDraftSaveRequest> Function(PublishDraft saved, File pick)>{
      'when the request carries no receipt': (saved, _) async =>
          receiptSave(saved, null),
      'when the receipt belongs to another fingerprint': (saved, _) async =>
          receiptSave(
              saved,
              PublishDraftUploadedMedia(
                  mediaContentFingerprint: 'f' * 64,
                  videoS3Key: 'uploads/$_owner/other.mp4')),
      'when the caption changed': (saved, _) async =>
          receiptSave(saved, receiptFor(saved), caption: 'แคปชั่นใหม่'),
      'when the watermark choice changed': (saved, _) async => receiptSave(
          saved, receiptFor(saved),
          watermarkEnabled: !saved.watermarkEnabled),
      'when the cover is another file with the same bytes': (saved, _) async {
        final copy = await fixture('regenerated-cover.jpg',
            File(saved.cover!.imagePath).readAsBytesSync());
        return receiptSave(saved, receiptFor(saved), coverImageFile: copy);
      },
      'when the video is the picked file, not the draft copy': (saved, pick) async =>
          receiptSave(saved, receiptFor(saved), videoFile: pick),
      'when the video may be moved into the draft': (saved, _) async =>
          receiptSave(saved, receiptFor(saved), moveVideoFile: true),
      'when the time is before the draft was created': (saved, _) async =>
          receiptSave(saved, receiptFor(saved),
              updatedAt: DateTime.utc(2026, 11, 27)),
    };

    for (final entry in cases.entries) {
      test(entry.key, () async {
        final sent = await sentDraft();
        final request = await entry.value(sent.saved, sent.video);
        final manifest = manifestFile('drafts').readAsStringSync();

        expect(await sent.store.updateUploadReceipt(request), isNull);

        expect(manifestFile('drafts').readAsStringSync(), manifest);
        expect(sent.promotions(), 1);
        expectNothingStaged('drafts');
      });
    }

    test('for a missing draft', () async {
      final sent = await sentDraft();
      await sent.store.deleteDraft(_draftId);

      expect(
          await sent.store
              .updateUploadReceipt(receiptSave(sent.saved, receiptFor(sent.saved))),
          isNull);
      expect(Directory(draftPath('drafts')).existsSync(), isFalse);
    });

    test('for an older manifest version', () async {
      final sent = await sentDraft();
      final legacy = jsonEncode(Map<String, Object?>.from(
          jsonDecode(manifestFile('drafts').readAsStringSync()) as Map)
        ..['version'] = legacyPublishDraftManifestVersion);
      manifestFile('drafts').writeAsStringSync(legacy, flush: true);

      expect(
          await sent.store
              .updateUploadReceipt(receiptSave(sent.saved, receiptFor(sent.saved))),
          isNull);
      expect(manifestFile('drafts').readAsStringSync(), legacy);
    });

    test('for a store that did not hash this draft itself, as after a restart',
        () async {
      final sent = await sentDraft();
      final request = receiptSave(sent.saved, receiptFor(sent.saved));
      final manifest = manifestFile('drafts').readAsStringSync();

      expect(await storeFor('drafts').updateUploadReceipt(request), isNull);
      expect(manifestFile('drafts').readAsStringSync(), manifest);
      // The store that saved the draft knows what its fingerprint covers.
      expect(await sent.store.updateUploadReceipt(request), isNotNull);
    });

    test(
        'when the saved fingerprint left out the cover but the new receipt '
        'brings one, which a full save fingerprints differently', () async {
      final video =
          await fixture('pick.mp4', List.generate(2048, (i) => i % 241));
      final cover = await fixture('cover.jpg', [5, 6, 7, 8]);
      final store = storeFor('drafts');
      // An earlier upload without a cover key, on channels that do not take
      // a cover: its fingerprint leaves the cover out.
      final noCoverFingerprint = await publishMediaContentFingerprint(
          videoFile: video, watermarkEnabled: false);
      final saved = await store.saveDraft(firstSave(
          video: video,
          cover: cover,
          platforms: {'YOUTUBE_SHORTS'},
          uploadedMedia: PublishDraftUploadedMedia(
              mediaContentFingerprint: noCoverFingerprint,
              videoS3Key: 'uploads/$_owner/earlier.mp4')));
      expect(saved.mediaContentFingerprint, noCoverFingerprint);
      final request = receiptSave(saved, receiptFor(saved));
      final manifest = manifestFile('drafts').readAsStringSync();

      expect(await store.updateUploadReceipt(request), isNull);
      expect(manifestFile('drafts').readAsStringSync(), manifest);

      // A full save of that request fingerprints the cover too and so drops
      // the receipt; the send then reports the receipt as not saved.
      final full = await store.saveDraft(request);
      expect(full.mediaContentFingerprint, isNot(noCoverFingerprint));
      expect(full.uploadedMedia, isNull);
    });
  });

  test(
      'a receipt the draft cannot read back restores the manifest and '
      'reports it, as a full save of it fails', () async {
    final video = await fixture('pick.mp4', List.generate(2048, (i) => i % 241));
    final cover = await fixture('cover.jpg', [5, 6, 7, 8]);
    final store = storeFor('drafts');
    final saved = await store.saveDraft(firstSave(video: video, cover: cover));
    final manifest = manifestFile('drafts').readAsStringSync();
    // A zero duration is written but never read back as a valid receipt.
    final request =
        receiptSave(saved, receiptFor(saved, videoDurationSeconds: 0));

    await expectLater(store.updateUploadReceipt(request),
        throwsA(isA<PublishDraftValidationException>()));

    expect(manifestFile('drafts').readAsStringSync(), manifest);
    final restored = (await store.loadDraft(_draftId))!;
    expect(restored.uploadedMedia, isNull);
    expect(restored.mediaContentFingerprint, saved.mediaContentFingerprint);
    await expectLater(store.saveDraft(request),
        throwsA(isA<PublishDraftValidationException>()));
    expect(manifestFile('drafts').readAsStringSync(), manifest);
  });
}
