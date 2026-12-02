import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft_store.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/clip_split_draft_service.dart';
import 'package:postdee_mobile/features/uploader/clip_split_plan.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';

// Audit 2026-12-03 (finding 1): a draft and a clip set remember the account
// set ("Account N") they post to. The number is optional, so drafts and clip
// sets saved by earlier builds load as before, and it is not media, so it
// never changes the fingerprint an upload receipt is matched by.

const _owner = 'owner-a';
final _now = DateTime.utc(2026, 12, 3, 9);

void main() {
  late Directory root;
  late File video;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('postdee-draft-set-test-');
    video = File('${root.path}/clip.mp4')
      ..writeAsBytesSync(List.generate(2048, (i) => i % 251));
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
  });

  FilePublishDraftStore storeFor(String folder,
          {Future<void> Function()? beforePromotion}) =>
      FilePublishDraftStore(
        rootDirectory: Directory('${root.path}/$folder/$_owner'),
        ownerRootBoundary: Directory('${root.path}/$folder'),
        ownerUserId: _owner,
        beforePromotion: beforePromotion,
      );

  File manifestOf(String folder, String id) =>
      File('${root.path}/$folder/$_owner/$id/manifest.json');

  Map<String, dynamic> readManifest(String folder, String id) =>
      jsonDecode(manifestOf(folder, id).readAsStringSync())
          as Map<String, dynamic>;

  PublishDraftSaveRequest request(
    String id, {
    int? accountSet,
    String? groupId,
    bool isSource = false,
    PublishDraftUploadedMedia? uploadedMedia,
    DateTime? updatedAt,
    File? videoFile,
  }) =>
      PublishDraftSaveRequest(
        id: id,
        createdAt: _now,
        updatedAt: updatedAt ?? _now,
        videoFile: videoFile ?? video,
        videoName: 'clip.mp4',
        videoSizeBytes: video.lengthSync(),
        videoWidth: 1080,
        videoHeight: 1920,
        caption: 'caption',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {'INSTAGRAM_REELS'},
        clipGroupId: groupId,
        isClipGroupSource: isSource,
        uploadedMedia: uploadedMedia,
        accountSet: accountSet,
      );

  group('single drafts', () {
    test('a draft saved with Account 2 reloads with Account 2', () async {
      final store = storeFor('drafts');
      final saved = await store.saveDraft(request('draft-1', accountSet: 2));
      expect(saved.accountSet, 2);
      expect(readManifest('drafts', 'draft-1')['accountSet'], 2);

      // A new store instance reads it back from disk, as after a restart.
      final reopened = storeFor('drafts');
      expect((await reopened.loadDraft('draft-1'))!.accountSet, 2);
      expect((await reopened.listDrafts()).single.accountSet, 2);
    });

    test('a draft saved without a set stores no field and loads as before',
        () async {
      final store = storeFor('drafts');
      final saved = await store.saveDraft(request('draft-1'));
      expect(saved.accountSet, isNull);
      expect(readManifest('drafts', 'draft-1').containsKey('accountSet'),
          isFalse);
      expect((await storeFor('drafts').loadDraft('draft-1'))!.accountSet,
          isNull);
    });

    test('a damaged set number is ignored and the draft still opens',
        () async {
      final store = storeFor('drafts');
      await store.saveDraft(request('draft-1', accountSet: 2));
      for (final damaged in <Object?>['2', 0, -1, 2.5, true]) {
        final manifest = readManifest('drafts', 'draft-1')
          ..['accountSet'] = damaged;
        manifestOf('drafts', 'draft-1')
            .writeAsStringSync(jsonEncode(manifest), flush: true);
        final loaded = await storeFor('drafts').loadDraft('draft-1');
        expect(loaded, isNotNull, reason: '$damaged');
        expect(loaded!.accountSet, isNull, reason: '$damaged');
      }
    });

    test('a set number below 1 is refused', () async {
      final store = storeFor('drafts');
      await expectLater(store.saveDraft(request('draft-1', accountSet: 0)),
          throwsA(anything));
      expect(await store.loadDraft('draft-1'), isNull);
    });

    test('the set is not media: same fingerprint, receipt written in place',
        () async {
      final withoutSet = await storeFor('plain').saveDraft(request('draft-1'));
      var promotions = 0;
      final store =
          storeFor('set', beforePromotion: () async => promotions++);
      final withSet = await store.saveDraft(request('draft-1', accountSet: 2));
      expect(withSet.mediaContentFingerprint,
          withoutSet.mediaContentFingerprint);
      expect(promotions, 1);

      final receipt = PublishDraftUploadedMedia(
          mediaContentFingerprint: withSet.mediaContentFingerprint!,
          videoS3Key: 'uploads/$_owner/clip.mp4');
      // As the send builds it: the saved draft's own clip and the receipt.
      final updated = await store.updateUploadReceipt(request('draft-1',
          accountSet: 2,
          videoFile: File(withSet.videoPath),
          uploadedMedia: receipt,
          updatedAt: _now.add(const Duration(minutes: 1))));
      expect(updated, isNotNull);
      // In place: no second copy of the clip was promoted.
      expect(promotions, 1);
      final reloaded = (await storeFor('set').loadDraft('draft-1'))!;
      expect(reloaded.accountSet, 2);
      expect(reloaded.uploadedMedia?.videoS3Key, 'uploads/$_owner/clip.mp4');
      expect(reloaded.mediaContentFingerprint,
          withSet.mediaContentFingerprint);
    });

    test('a receipt saved by an earlier build still matches after the set '
        'is added', () async {
      final store = storeFor('drafts');
      final legacy = await store.saveDraft(request('draft-1'));
      final receipt = PublishDraftUploadedMedia(
          mediaContentFingerprint: legacy.mediaContentFingerprint!,
          videoS3Key: 'uploads/$_owner/clip.mp4');
      final withReceipt =
          await store.saveDraft(request('draft-1', uploadedMedia: receipt));
      // The next save of this build adds the set; the receipt stays valid.
      final next = await store.saveDraft(request('draft-1',
          accountSet: 2,
          uploadedMedia: withReceipt.uploadedMedia,
          updatedAt: _now.add(const Duration(minutes: 1))));
      expect(next.accountSet, 2);
      expect(next.uploadedMedia?.videoS3Key, 'uploads/$_owner/clip.mp4');
      expect(next.mediaContentFingerprint, legacy.mediaContentFingerprint);
    });
  });

  group('clip sets', () {
    ClipGroupDraft clipSet({int? accountSet}) => ClipGroupDraft(
          id: 'group-a',
          ownerUserId: _owner,
          sourceDraftId: 'original',
          title: 'Source clip',
          sharedCaption: 'Shared caption',
          deliveryMode: ClipGroupDeliveryMode.immediate,
          createdAt: _now,
          updatedAt: _now,
          accountSet: accountSet,
          items: [
            for (var i = 0; i < 2; i++)
              ClipGroupItem(
                draftId: 'part-$i',
                index: i,
                sourceStartSeconds: i * 30,
                sourceEndSeconds: (i + 1) * 30,
                platformApiValues: const {'INSTAGRAM_REELS'},
              ),
          ],
        );

    test('the set round-trips and older journals have none', () {
      final original = clipSet(accountSet: 2);
      final json = original.toJson();
      expect(json['accountSet'], 2);
      // Not a new journal version: earlier builds read the rest as before.
      expect(json['version'], 1);
      final restored = ClipGroupDraft.fromJson(
          jsonDecode(jsonEncode(json)) as Map<String, dynamic>);
      expect(restored.accountSet, 2);
      expect(restored.copyWith(sharedCaption: 'Edited').accountSet, 2);
      expect(restored.copyWith(accountSet: 3).accountSet, 3);
      expect(restored.copyWith(accountSet: null).accountSet, isNull);

      final legacy = clipSet().toJson();
      expect(legacy.containsKey('accountSet'), isFalse);
      expect(ClipGroupDraft.fromJson(legacy).accountSet, isNull);
    });

    test('a damaged or invalid set is refused', () {
      expect(
          () => ClipGroupDraft.fromJson(
              {...clipSet().toJson(), 'accountSet': 'two'}),
          throwsFormatException);
      expect(() => validateClipGroupDraft(clipSet(accountSet: 0)),
          throwsFormatException);
    });

    test('the file store keeps the set and refuses a change once a part '
        'may have reached PostDee', () async {
      final store = storeFor('groups');
      await store.saveDraft(request('original'));
      for (var i = 0; i < 2; i++) {
        await store.saveDraft(request('part-$i', groupId: 'group-a'));
      }
      final first =
          await store.saveClipGroup(clipSet(accountSet: 2), expectedRevision: null);
      expect((await storeFor('groups').loadClipGroup('group-a'))!.accountSet,
          2);

      // Before anything is sent the member may still choose another set.
      final changed = await store.saveClipGroup(first.copyWith(accountSet: 3),
          expectedRevision: first.revision);
      expect(changed.accountSet, 3);

      final accepted = await store.saveClipGroup(
          changed.copyWith(items: [
            changed.items.first.copyWith(acceptedPostId: 'accepted-0'),
            changed.items.last,
          ]),
          expectedRevision: changed.revision);
      for (final next in <int?>[1, null]) {
        await expectLater(
            store.saveClipGroup(accepted.copyWith(accountSet: next),
                expectedRevision: accepted.revision),
            throwsA(isA<ClipGroupDraftException>()),
            reason: '$next');
      }
      expect((await store.loadClipGroup('group-a'))!.accountSet, 3);
    });

    test('an upload receipt on a part also fixes the set', () async {
      final store = storeFor('groups');
      await store.saveDraft(request('original'));
      for (var i = 0; i < 2; i++) {
        await store.saveDraft(request('part-$i', groupId: 'group-a'));
      }
      final first =
          await store.saveClipGroup(clipSet(accountSet: 2), expectedRevision: null);
      final prepared = (await store.loadDraft('part-0'))!;
      await store.saveDraft(request('part-0',
          groupId: 'group-a',
          uploadedMedia: PublishDraftUploadedMedia(
              mediaContentFingerprint: prepared.mediaContentFingerprint!,
              videoS3Key: 'uploads/$_owner/part-0.mp4')));
      await expectLater(
          store.saveClipGroup(first.copyWith(accountSet: 1),
              expectedRevision: first.revision),
          throwsA(isA<ClipGroupDraftException>()));
      // Other edits still save and keep the set.
      final edited = await store.saveClipGroup(
          first.copyWith(sharedCaption: 'New words'),
          expectedRevision: first.revision);
      expect(edited.accountSet, 2);
    });
  });

  group('splitting a draft into a clip set', () {
    Future<ClipSegmentBatchResult> segment(ClipSegmentRequest request) async {
      final parts = [
        for (final range in request.ranges)
          ClipSegmentResult(
            file: File('${root.path}/part_${range.index}.mp4')
              ..writeAsBytesSync(List.filled(256, range.index)),
            fileName: 'part_${range.index}.mp4',
            index: range.index,
            startSeconds: range.startSeconds,
            endSeconds: range.endSeconds,
            metadata: PublishMediaMetadata(
              durationSeconds: range.endSeconds - range.startSeconds,
              width: 1080,
              height: 1920,
              sizeBytes: 256,
              hasAudio: true,
              videoCodec: 'h264',
              audioCodec: 'aac',
              fps: 30,
            ),
          ),
      ];
      return ClipSegmentBatchResult(parts: parts);
    }

    for (final remembered in <int?>[2, null]) {
      test('the clip set takes the set of the draft it was split from '
          '($remembered)',
          () async {
        final store = storeFor('split');
        final original =
            await store.saveDraft(request('original', accountSet: remembered));
        var next = 0;
        final result = await ClipSplitDraftService(
          segmenter: segment,
          now: () => _now,
          createDraftId: () => 'split_${++next}',
        ).call(ClipSplitDraftRequest(
          plan: ClipSplitPlan.create(
            sourceDurationSeconds: 270,
            platforms: {
              SocialPlatform.facebookReels,
              SocialPlatform.youtubeShorts,
              SocialPlatform.instagramReels,
            },
            mode: ClipSplitMode.affectedChannels,
          ),
          inputFile: File(original.videoPath),
          fileName: 'clip.mp4',
          store: store,
          ownerUserId: _owner,
          caption: 'caption',
          sourceMetadata: PublishMediaMetadata(
            durationSeconds: 270,
            width: 1080,
            height: 1920,
            sizeBytes: video.lengthSync(),
            hasAudio: true,
          ),
          sourceDraftId: original.id,
        ));
        final group = result.group!;
        expect(group.accountSet, remembered);
        expect((await storeFor('split').loadClipGroup(group.id))!.accountSet,
            remembered);
        // The original keeps its own set, also as the clip set's source.
        final source = (await storeFor('split').loadDraft('original'))!;
        expect(source.clipGroupId, group.id);
        expect(source.accountSet, remembered);
      });
    }
  });
}
