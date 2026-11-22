import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

const _owner = 'trim-store-owner';
const _channels = {'TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS'};

final _fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);
final _shortsRange =
    ChannelTrimRange.snapped(startSeconds: 12.25, endSeconds: 191.75);
final _plan = ChannelTrimPlan(
  sourceDurationSeconds: 252,
  ranges: {
    SocialPlatform.facebookReels: _fbRange,
    SocialPlatform.youtubeShorts: _shortsRange,
  },
);

const _metadata = PublishMediaMetadata(
  durationSeconds: 89.5,
  width: 1080,
  height: 1920,
  sizeBytes: 4,
  hasAudio: true,
  videoCodec: 'h264',
  audioCodec: 'aac',
  fps: 30,
  container: 'mov,mp4,m4a,3gp,3g2,mj2',
);

void main() {
  late Directory root;
  late File video;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('postdee-trim-drafts-');
    video = File('${root.path}${Platform.pathSeparator}source.mp4');
    await video.writeAsBytes([1, 2, 3, 4], flush: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  FilePublishDraftStore store() => FilePublishDraftStore(
        rootDirectory: Directory('${root.path}/store/$_owner'),
        ownerRootBoundary: Directory('${root.path}/store'),
        ownerUserId: _owner,
      );

  File manifestFile() =>
      File('${root.path}/store/$_owner/draft-1/manifest.json');
  Future<Map<String, Object?>> readManifest() async =>
      Map<String, Object?>.from(
          jsonDecode(await manifestFile().readAsString()) as Map);
  Future<void> writeManifest(Map<String, Object?> manifest) =>
      manifestFile().writeAsString(jsonEncode(manifest), flush: true);

  PublishDraftSaveRequest request({
    ChannelTrimPlan? channelTrimPlan,
    PublishDraftUploadedMedia? uploadedMedia,
    PlatformSchedulePlan? platformSchedulePlan,
  }) =>
      PublishDraftSaveRequest(
        id: 'draft-1',
        createdAt: DateTime.utc(2026, 11, 22, 1),
        updatedAt: DateTime.utc(2026, 11, 22, 2),
        videoFile: video,
        videoName: 'long-clip.mp4',
        videoSizeBytes: 4,
        videoWidth: 1080,
        videoHeight: 1920,
        caption: 'คลิปยาว',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: _channels,
        platformSettings: const PlatformPublishSettings(),
        channelTrimPlan: channelTrimPlan,
        uploadedMedia: uploadedMedia,
        platformSchedulePlan: platformSchedulePlan,
      );

  Future<String> sourceFingerprint() =>
      publishMediaContentFingerprint(videoFile: video, watermarkEnabled: false);

  group('trim plan', () {
    test('save and reload keep every range and the source length', () async {
      final drafts = store();
      final saved = await drafts.saveDraft(request(channelTrimPlan: _plan));
      final reloaded = (await drafts.loadDraft('draft-1'))!;

      expect(saved.channelTrimPlan, _plan);
      expect(reloaded.channelTrimPlan, _plan);
      expect((await readManifest())['channelTrimPlan'], _plan.toJson());
      expect((await drafts.listDrafts()).single.channelTrimPlan, _plan);
    });

    test('no plan or an empty plan writes no key', () async {
      final drafts = store();
      await drafts.saveDraft(request());
      expect((await readManifest()).containsKey('channelTrimPlan'), isFalse);
      expect((await drafts.loadDraft('draft-1'))!.channelTrimPlan, isNull);

      await drafts.saveDraft(request(
          channelTrimPlan: const ChannelTrimPlan(sourceDurationSeconds: 252)));
      expect((await readManifest()).containsKey('channelTrimPlan'), isFalse);
    });

    test('a damaged plan reads as no plan and never hides the draft', () async {
      final drafts = store();
      await drafts.saveDraft(request(channelTrimPlan: _plan));
      final manifest = await readManifest();
      for (final damaged in <Object?>[
        'garbage',
        7,
        const ['FACEBOOK_REELS'],
        {'ranges': 'none'},
        {
          'source': -1,
          'ranges': {
            'FACEBOOK_REELS': {'start': 10, 'end': 5},
            'MYSPACE': {'start': 0, 'end': 1},
          },
        },
      ]) {
        manifest['channelTrimPlan'] = damaged;
        await writeManifest(manifest);
        final loaded = await drafts.loadDraft('draft-1');
        expect(loaded, isNotNull, reason: '$damaged');
        expect(loaded!.channelTrimPlan, isNull, reason: '$damaged');
        expect(loaded.caption, 'คลิปยาว');
      }
    });

    test('an in-place schedule checkpoint keeps the plan', () async {
      final drafts = store();
      await drafts.saveDraft(request(channelTrimPlan: _plan));
      final updated = await drafts.updatePlatformSchedulePlan('draft-1',
          plan: const PlatformSchedulePlan(
              submissionStarted: true, splitForTrim: true),
          updatedAt: DateTime.utc(2026, 11, 22, 3));
      expect(updated!.channelTrimPlan, _plan);
      expect(updated.platformSchedulePlan!.splitForTrim, isTrue);
      expect((await readManifest())['channelTrimPlan'], _plan.toJson());
    });
  });

  group('upload receipt', () {
    test('a receipt with several files round-trips', () async {
      final fingerprint = await sourceFingerprint();
      final receipt = PublishDraftUploadedMedia.fromVideos(
        mediaContentFingerprint: fingerprint,
        coverImageS3Key: 'uploads/cover.jpg',
        videos: [
          PublishDraftUploadedVideo(
            videoS3Key: 'uploads/fb.mp4',
            range: _fbRange,
            videoDurationSeconds: 89.5,
            videoMetadata: _metadata,
          ),
          PublishDraftUploadedVideo(
            videoS3Key: 'uploads/whole.mp4',
            videoPreparationPolicy: tikTokVideoPreparationPolicy,
            videoDurationSeconds: 252,
          ),
          PublishDraftUploadedVideo(
            videoS3Key: 'uploads/shorts.mp4',
            range: _shortsRange,
            videoMetadata: _metadata,
          ),
        ],
      );
      final drafts = store();
      await drafts
          .saveDraft(request(channelTrimPlan: _plan, uploadedMedia: receipt));
      final reloaded = (await drafts.loadDraft('draft-1'))!.uploadedMedia!;

      expect(reloaded.mediaContentFingerprint, fingerprint);
      expect(reloaded.coverImageS3Key, 'uploads/cover.jpg');
      expect(reloaded.hasTrimmedVideos, isTrue);
      final videos = reloaded.videos;
      expect(videos.map((video) => video.videoS3Key),
          ['uploads/fb.mp4', 'uploads/whole.mp4', 'uploads/shorts.mp4']);
      expect(
          videos.map((video) => video.range), [_fbRange, null, _shortsRange]);
      expect(videos[0].videoDurationSeconds, 89.5);
      expect(videos[0].videoMetadata!.toJson(), _metadata.toJson());
      expect(videos[1].videoPreparationPolicy, tikTokVideoPreparationPolicy);
      expect(videos[1].videoMetadata, isNull);
      expect(videos[2].videoDurationSeconds, isNull);

      final json = (await readManifest())['uploadedMedia'] as Map;
      expect(json['videoS3Key'], 'uploads/fb.mp4');
      expect(json['videoRange'], _fbRange.toJson());
      expect((json['additionalVideos'] as List).length, 2);
    });

    test('each file keeps its own platform copies across a reload', () async {
      final fingerprint = await sourceFingerprint();
      const portrait = PublishMediaMetadata(
          durationSeconds: 179.5,
          width: 1080,
          height: 1920,
          sizeBytes: 8,
          hasAudio: true,
          videoCodec: 'h264',
          audioCodec: 'aac',
          fps: 30,
          sampleRate: 48000,
          channels: 2,
          container: 'mov,mp4,m4a,3gp,3g2,mj2');
      final receipt = PublishDraftUploadedMedia.fromVideos(
        mediaContentFingerprint: fingerprint,
        videos: [
          const PublishDraftUploadedVideo(
            videoS3Key: 'uploads/whole.mp4',
            videoPreparationPolicy: tikTokVideoPreparationPolicy,
            platformVideoS3Keys: {'FACEBOOK_REELS': 'uploads/whole-9x16.mp4'},
            platformVideoMetadata: {'uploads/whole-9x16.mp4': portrait},
          ),
          PublishDraftUploadedVideo(
            videoS3Key: 'uploads/shorts.mp4',
            range: _shortsRange,
            videoMetadata: _metadata,
            platformVideoS3Keys: const {
              'YOUTUBE_SHORTS': 'uploads/shorts-9x16.mp4'
            },
            platformVideoMetadata: const {
              'uploads/shorts-9x16.mp4': portrait
            },
          ),
        ],
      );
      expect(receipt.platformVideoS3Keys,
          {'FACEBOOK_REELS': 'uploads/whole-9x16.mp4'});
      final drafts = store();
      await drafts
          .saveDraft(request(channelTrimPlan: _plan, uploadedMedia: receipt));
      final reloaded = (await drafts.loadDraft('draft-1'))!.uploadedMedia!;
      final videos = reloaded.videos;
      expect(videos[0].platformVideoS3Keys,
          {'FACEBOOK_REELS': 'uploads/whole-9x16.mp4'});
      expect(videos[1].range, _shortsRange);
      expect(videos[1].platformVideoS3Keys,
          {'YOUTUBE_SHORTS': 'uploads/shorts-9x16.mp4'});
      expect(
          videos[1].platformVideoMetadata['uploads/shorts-9x16.mp4']!.toJson(),
          portrait.toJson());

      // A copy that repeats its own file's key is refused like any other
      // damaged upload record.
      final manifest = await readManifest();
      final json = Map<String, Object?>.from(manifest['uploadedMedia'] as Map);
      final additional = [
        {
          ...Map<String, Object?>.from(
              (json['additionalVideos'] as List).single as Map),
          'platformVideoS3Keys': {'YOUTUBE_SHORTS': 'uploads/shorts.mp4'},
          'platformVideoMetadata': null,
        }
      ]..single.remove('platformVideoMetadata');
      manifest['uploadedMedia'] = {...json, 'additionalVideos': additional};
      await writeManifest(manifest);
      expect(await drafts.loadDraft('draft-1'), isNull);
    });

    test('a receipt without trims keeps its exact historical shape', () async {
      final fingerprint = await sourceFingerprint();
      final drafts = store();
      await drafts.saveDraft(request(
          uploadedMedia: PublishDraftUploadedMedia(
              mediaContentFingerprint: fingerprint,
              videoS3Key: 'uploads/whole.mp4',
              videoPreparationPolicy: tikTokVideoPreparationPolicy,
              videoDurationSeconds: 10)));
      final json = (await readManifest())['uploadedMedia'] as Map;
      expect(json.keys.toSet(), {
        'mediaContentFingerprint',
        'videoS3Key',
        'coverImageS3Key',
        'videoPreparationPolicy',
        'videoDurationSeconds',
      });
      final reloaded = (await drafts.loadDraft('draft-1'))!.uploadedMedia!;
      expect(reloaded.videoRange, isNull);
      expect(reloaded.additionalVideos, isEmpty);
      expect(reloaded.hasTrimmedVideos, isFalse);
      expect(reloaded.videos.single.videoS3Key, 'uploads/whole.mp4');
    });

    test('a damaged upload record makes the draft unreadable, as before',
        () async {
      final fingerprint = await sourceFingerprint();
      final drafts = store();
      await drafts.saveDraft(request(
          uploadedMedia: PublishDraftUploadedMedia.fromVideos(
              mediaContentFingerprint: fingerprint,
              videos: [
            const PublishDraftUploadedVideo(videoS3Key: 'uploads/whole.mp4'),
            PublishDraftUploadedVideo(
                videoS3Key: 'uploads/fb.mp4', range: _fbRange),
          ])));
      final manifest = await readManifest();
      final receipt =
          Map<String, Object?>.from(manifest['uploadedMedia'] as Map);
      for (final damaged in <Object?>[
        'garbage',
        [
          {
            'range': {'start': 5, 'end': 1},
            'videoS3Key': 'uploads/fb.mp4'
          }
        ],
        [
          {'range': null}
        ],
      ]) {
        manifest['uploadedMedia'] = {...receipt, 'additionalVideos': damaged};
        await writeManifest(manifest);
        expect(await drafts.loadDraft('draft-1'), isNull, reason: '$damaged');
      }
      manifest['uploadedMedia'] = {...receipt, 'videoRange': 'all'};
      await writeManifest(manifest);
      expect(await drafts.loadDraft('draft-1'), isNull);
    });
  });

  test('the trim split marker round-trips and older plans read without it', () {
    const plan = PlatformSchedulePlan(
        times: {SocialPlatform.tiktok: null}, splitForTrim: true);
    expect(plan.toJson()['trimSplit'], isTrue);
    expect(PlatformSchedulePlan.fromJson(plan.toJson()), plan);
    expect(plan.markStarted().splitForTrim, isTrue);
    expect(plan.withAccepted(SocialPlatform.tiktok, 'post-1').splitForTrim,
        isTrue);
    expect(plan.normalizedFor({SocialPlatform.tiktok}).splitForTrim, isTrue);
    expect(plan.forNewAttempt({SocialPlatform.tiktok}).splitForTrim, isFalse);

    const own = PlatformSchedulePlan(times: {SocialPlatform.tiktok: null});
    expect(own.toJson().containsKey('trimSplit'), isFalse);
    expect(PlatformSchedulePlan.fromJson(own.toJson())!.splitForTrim, isFalse);
    expect(own == plan, isFalse);
  });
}
