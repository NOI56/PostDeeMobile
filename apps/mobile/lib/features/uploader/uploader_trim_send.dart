part of 'uploader_screen.dart';

/// What one post request carries for its video.
typedef _PostMedia = ({
  String videoS3Key,
  String? mediaContentFingerprint,
  int? coverFrameTimeMs,
});

/// Temporary files of one trimmed send. The send's `finally` deletes them.
class _TrimSendWork {
  WatermarkedVideoResult? watermarked;
  ClipSegmentBatchResult? segments;
  final List<TikTokPreparedVideoResult> prepared = [];

  /// Tries every file before reporting the first failure.
  Future<void> cleanup() async {
    Object? failure;
    for (final video in List.of(prepared)) {
      try {
        await video.cleanupTemporaryFiles();
        prepared.remove(video);
      } catch (error) {
        failure ??= error;
      }
    }
    final batch = segments;
    if (batch != null) {
      try {
        await batch.cleanupTemporaryFiles();
        segments = null;
      } catch (error) {
        failure ??= error;
      }
    }
    final watermark = watermarked;
    if (watermark != null) {
      try {
        await watermark.cleanupTemporaryFiles();
        watermarked = null;
      } catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
  }
}

/// One file this send prepares, then uploads.
class _TrimPreparedFile {
  _TrimPreparedFile(this.need, {required this.file, required this.fileName});

  final ChannelTrimSendFile need;
  File file;
  String fileName;
  int? width;
  int? height;
  String? preparationPolicy;
  double? durationSeconds;
  PublishMediaMetadata? metadata;
}

const _trimMediaPlatforms = {
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
};

/// Sending with trimmed channels: each channel's own file is cut from the
/// clip, prepared, checked and uploaded once, and every upload is recorded
/// in the draft before any post request.
extension _UploaderTrimSend on _UploaderScreenState {
  /// The trimmed parts of [platforms] for this send, or null when the send
  /// has nothing trimmed and keeps the whole-clip path unchanged. A receipt
  /// or plan from an earlier trimmed attempt keeps a send on this path even
  /// when no part is left to send, so every channel finds its own file.
  Map<SocialPlatform, ChannelTrimRange>? _trimSendRanges({
    required Set<SocialPlatform> platforms,
    required PublishDraftUploadedMedia? receipt,
    required PlatformSchedulePlan? separatePlan,
  }) {
    if (!_channelTrimAvailable) return null;
    final ranges = _channelTrimRangesFor(platforms);
    if (ranges.isEmpty &&
        !(receipt?.hasTrimmedVideos ?? false) &&
        separatePlan?.splitForTrim != true) {
      return null;
    }
    return ranges;
  }

  /// What [platform]'s post carries for [video].
  _PostMedia _trimPostMedia(
    PublishDraftUploadedVideo video, {
    required String sourceFingerprint,
    required int? coverFrameTimeMs,
  }) {
    final media = channelTrimPostMedia(
        video: video,
        sourceFingerprint: sourceFingerprint,
        coverFrameTimeMs: coverFrameTimeMs);
    return (
      videoS3Key: media.videoS3Key,
      mediaContentFingerprint: media.mediaContentFingerprint,
      coverFrameTimeMs: media.coverFrameTimeMs,
    );
  }

  /// Each channel's file in [receipt] for a recovery lookup, or null when
  /// [draft] has nothing trimmed. A channel without a file was never sent.
  Map<SocialPlatform, PublishDraftUploadedVideo>? _trimRecoveryFiles({
    required PublishDraft draft,
    required PublishDraftUploadedMedia receipt,
    required Set<SocialPlatform> platforms,
  }) {
    if (!_channelTrimAvailable) return null;
    final ranges = _channelTrimRangesFor(platforms,
        plan: draft.channelTrimPlan ?? ChannelTrimPlan.empty,
        tikTokMode: draft.platformSettings.tiktokPublishMode);
    if (ranges.isEmpty &&
        !receipt.hasTrimmedVideos &&
        draft.platformSchedulePlan?.splitForTrim != true) {
      return null;
    }
    return {
      for (final platform in platforms)
        if (channelTrimReceiptVideo(receipt,
                platform: platform, range: ranges[platform])
            case final video?)
          platform: video,
    };
  }

  /// Keeps each sent file's still for its post tile, from the clip on this
  /// phone: a trimmed part's still is the clip's frame at the part's start
  /// plus the part's cover time.
  void _rememberTrimmedSentPosts({
    required File source,
    required Iterable<PublishDraftUploadedVideo> videos,
    required String sourceFingerprint,
    required String? coverImageS3Key,
    required int? coverFrameTimeMs,
  }) {
    final seen = <String>{};
    for (final video in videos) {
      if (!seen.add(video.videoS3Key)) continue;
      final media = _trimPostMedia(video,
          sourceFingerprint: sourceFingerprint,
          coverFrameTimeMs: coverFrameTimeMs);
      final range = video.range;
      PostThumbnailStore.instance.rememberSentPost(
        video: source,
        videoS3Key: media.videoS3Key,
        coverImageS3Key: coverImageS3Key,
        frameTimeMs: media.coverFrameTimeMs,
        videoFrameTimeMs: range == null
            ? null
            : range.startMilliseconds + (media.coverFrameTimeMs ?? 0),
      );
    }
  }

  /// Prepares, checks and uploads every file the trimmed send still needs,
  /// then saves the receipt with all of them. Returns each sent channel's
  /// file and the cover key. Throws before any post request on a problem.
  Future<
      ({
        Map<SocialPlatform, PublishDraftUploadedVideo> files,
        String? coverImageS3Key,
        PlatformPublishSettings settings,
        bool uploaded,
        bool appliedWatermark,
      })> _prepareTrimmedSend({
    required _TrimSendWork work,
    required PublishDraft draft,
    required File sourceFile,
    required String fileName,
    required int sizeBytes,
    required int? width,
    required int? height,
    required Set<SocialPlatform> platforms,
    required Map<SocialPlatform, ChannelTrimRange> ranges,
    required PublishDraftUploadedMedia? receipt,
    required String mediaContentFingerprint,
    required bool combined,
    required bool applyWatermark,
    required bool tikTokDirect,
    required int tikTokMaxDurationSeconds,
    required String caption,
    required PlatformPublishSettings settings,
    required void Function(PublishFlowStage stage, double fraction) report,
    required void Function() ensureOwned,
    required bool Function() isCancelled,
    required bool Function() cancelRequested,
  }) async {
    var requestSettings = settings;
    final assignment = assignChannelTrimFiles(
        platforms: platforms, ranges: ranges, receipt: receipt);
    final distinctFiles = {
          for (final video in assignment.reused.values) video.videoS3Key
        }.length +
        assignment.needed.length;
    if (combined && distinctFiles > 1) {
      // One combined request carries one file. The uploads were made for a
      // combined post, which may already have reached the server under this
      // draft's request id; per-channel posts could send a channel twice.
      throw const ApiException(
          'ข้อมูลในร่างเปลี่ยนจากคำขอเดิม ร่างยังอยู่ในเครื่อง กรุณาตรวจปลายทางก่อนเริ่มรายการโพสต์ใหม่',
          statusCode: 409,
          code: idempotencyKeyReusedCode);
    }
    final platformCaptions = requestSettings.usePlatformCaptions
        ? requestSettings.platformCaptions
        : const <SocialPlatform, String>{};

    // Files uploaded earlier are checked as the whole-clip receipt is.
    final reusedGroups = <String, Set<SocialPlatform>>{};
    for (final entry in assignment.reused.entries) {
      reusedGroups
          .putIfAbsent(entry.value.videoS3Key, () => <SocialPlatform>{})
          .add(entry.key);
    }
    for (final group in reusedGroups.entries) {
      if (!group.value.any(_trimMediaPlatforms.contains)) continue;
      final video = assignment.reused[group.value.first]!;
      final problem = validatePlatformPublishPreflight(
          selectedPlatforms: group.value,
          caption: caption,
          platformCaptions: platformCaptions,
          media: video.videoMetadata,
          requireMedia: true);
      if (problem != null) {
        throw ApiException(
            video.videoMetadata == null
                ? 'ร่างนี้มีไฟล์อัปโหลดเดิมที่ยังไม่มีข้อมูลตรวจคลิป '
                    'เก็บร่างไว้แล้ว กรุณาตรวจรายการโพสต์ก่อนเริ่มรายการใหม่'
                : problem.message,
            statusCode: 400,
            code: problem.code);
      }
    }
    final reusedTikTok = assignment.reused[SocialPlatform.tiktok];
    if (tikTokDirect && reusedTikTok != null) {
      requestSettings = requestSettings.copyWith(
          tiktokVideoDurationSeconds: reusedTikTok.videoDurationSeconds);
    }

    final needed = assignment.needed;
    if (needed.isEmpty) {
      return (
        files: Map<SocialPlatform, PublishDraftUploadedVideo>.of(
            assignment.reused),
        coverImageS3Key: receipt?.coverImageS3Key,
        settings: requestSettings,
        uploaded: false,
        appliedWatermark: applyWatermark,
      );
    }

    var baseFile = sourceFile;
    var baseFileName = fileName;
    var baseSizeBytes = sizeBytes;
    if (applyWatermark) {
      ensureOwned();
      _updateChannelTrimState(
          () => _successMessage = 'กำลังใส่ลายน้ำวิดีโอ...');
      report(PublishFlowStage.applyingWatermark, 0.38);
      final watermarked =
          await _applyAutoWatermark(inputFile: sourceFile, fileName: fileName);
      work.watermarked = watermarked;
      ensureOwned();
      baseFile = watermarked.file;
      baseFileName = watermarked.fileName;
      baseSizeBytes = watermarked.sizeBytes;
    }

    final files = <_TrimPreparedFile>[];
    for (final need in needed) {
      if (need.range == null) {
        files
            .add(_TrimPreparedFile(need, file: baseFile, fileName: baseFileName)
              ..width = width
              ..height = height);
      }
    }
    final cuts = needed.where((need) => need.range != null).toList();
    if (cuts.isNotEmpty) {
      ensureOwned();
      report(PublishFlowStage.preparing, 0.4);
      final segmentRanges = <ClipSegmentRange>[];
      for (var index = 0; index < cuts.length; index++) {
        final range = cuts[index].range!;
        final bounds = channelTrimSegmentBounds([
          for (final platform in cuts[index].platforms)
            _channelTrimRule(platform,
                tikTokMaxDurationSeconds: tikTokMaxDurationSeconds)!,
        ]);
        segmentRanges.add(ClipSegmentRange(
          index: index,
          startSeconds: range.startSeconds,
          endSeconds: range.endSeconds,
          minimumDurationSeconds: bounds.minimumSeconds,
          maximumDurationSeconds: bounds.maximumSeconds,
        ));
      }
      final segment = widget.segmentClip ?? FfmpegClipSegmenter().call;
      final ClipSegmentBatchResult batch;
      try {
        batch = await segment(ClipSegmentRequest(
          inputFile: baseFile,
          fileName: baseFileName,
          ranges: segmentRanges,
          isCancelled: isCancelled,
          // The upright size the seller sees, as clip split passes it.
          displayWidth: draft.videoWidth,
          displayHeight: draft.videoHeight,
        ));
      } on ClipSegmentException catch (error) {
        if (error.isCancelled || cancelRequested()) {
          throw const _PublishCancelledException();
        }
        ensureOwned();
        throw ApiException(error.message,
            statusCode: 400, code: 'PUBLISH_TRIM_FAILED');
      }
      work.segments = batch;
      ensureOwned();
      for (var index = 0; index < cuts.length; index++) {
        final parts = batch.parts.where((part) => part.index == index);
        if (parts.length != 1) {
          throw const ApiException(
              'ตัดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่',
              statusCode: 400,
              code: 'PUBLISH_TRIM_FAILED');
        }
        final part = parts.single;
        files.add(_TrimPreparedFile(cuts[index],
            file: part.file, fileName: part.fileName)
          ..width = part.metadata.width
          ..height = part.metadata.height);
      }
    }

    for (final prepared in files) {
      if (!prepared.need.needsTikTokPreparation) continue;
      ensureOwned();
      _updateChannelTrimState(
          () => _successMessage = 'กำลังเตรียมวิดีโอ TikTok เป็น 30 FPS...');
      report(PublishFlowStage.preparing, 0.42);
      final prepare =
          widget.prepareTikTokVideo ?? FfmpegTikTokVideoPreparer().call;
      final result = await prepare(TikTokVideoPreparationRequest(
        inputFile: prepared.file,
        fileName: prepared.fileName,
        isCancelled: isCancelled,
        maxDurationSeconds: tikTokMaxDurationSeconds,
      ));
      work.prepared.add(result);
      ensureOwned();
      if (result.videoPreparationPolicy != tikTokVideoPreparationPolicy) {
        throw const TikTokVideoPreparationException(
            'วิดีโอ TikTok ยังไม่ผ่านการตรวจ จึงหยุดก่อนอัปโหลด');
      }
      prepared
        ..file = result.file
        ..fileName = result.fileName
        ..width = result.width
        ..height = result.height
        ..preparationPolicy = result.videoPreparationPolicy
        ..durationSeconds = result.durationSeconds;
      if (tikTokDirect) {
        requestSettings = requestSettings.copyWith(
            tiktokVideoDurationSeconds: result.durationSeconds);
        await _revalidateTikTokDirect(requestSettings, validateDuration: true);
        ensureOwned();
      }
    }

    // The exact outgoing file of each channel is measured before upload.
    for (final prepared in files) {
      if (!prepared.need.platforms.any(_trimMediaPlatforms.contains)) continue;
      final PublishMediaMetadata media;
      try {
        media = await (widget.probePublishMedia ??
            const FfmpegPublishMediaProbe().call)(prepared.file);
      } catch (_) {
        ensureOwned();
        throw const ApiException(
            'อ่านรายละเอียดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด '
            'กรุณาลองใหม่หรือเลือกคลิปอีกครั้ง',
            statusCode: 400,
            code: 'PUBLISH_MEDIA_UNVERIFIED');
      }
      ensureOwned();
      final problem = validatePlatformPublishPreflight(
          selectedPlatforms: prepared.need.platforms,
          caption: caption,
          platformCaptions: platformCaptions,
          media: media,
          requireMedia: true);
      if (problem != null) {
        throw ApiException(problem.message,
            statusCode: 400, code: problem.code);
      }
      prepared
        ..metadata = media
        ..durationSeconds ??= media.durationSeconds;
    }

    final rawCreateUpload = widget.createUpload ?? _apiClient.createUpload;
    final rawUploadVideoFile = widget.uploadVideoFile ??
        (UploadResult upload, File file) => _apiClient
            .uploadVideoFile(upload, file, isCancelled: cancelRequested);
    Future<UploadResult> createUpload(CreateUploadRequest request) async {
      ensureOwned();
      final result = await rawCreateUpload(request);
      ensureOwned();
      return result;
    }

    Future<void> uploadVideoFile(UploadResult upload, File file) async {
      ensureOwned();
      await rawUploadVideoFile(upload, file);
      ensureOwned();
    }

    final uploaded = <PublishDraftUploadedVideo>[];
    final byRange = <ChannelTrimRange?, PublishDraftUploadedVideo>{};
    for (var index = 0; index < files.length; index++) {
      final prepared = files[index];
      report(
          PublishFlowStage.uploadingVideo, 0.5 + 0.22 * index / files.length);
      final upload = await createAndUploadFileWithRetry(
        request: CreateUploadRequest(
          fileName: prepared.fileName,
          contentType: 'video/mp4',
          sizeBytes:
              prepared.need.range == null && prepared.preparationPolicy == null
                  ? baseSizeBytes
                  : prepared.file.lengthSync(),
          width: prepared.width,
          height: prepared.height,
        ),
        file: prepared.file,
        createUpload: createUpload,
        uploadFile: uploadVideoFile,
        onRetry: () {
          report(PublishFlowStage.retryingUpload, 0.55);
          _updateChannelTrimState(
              () => _successMessage = 'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...');
        },
      );
      ensureOwned();
      final video = PublishDraftUploadedVideo(
        range: prepared.need.range,
        videoS3Key: upload.videoS3Key,
        videoPreparationPolicy: prepared.preparationPolicy,
        videoDurationSeconds: prepared.durationSeconds,
        videoMetadata: prepared.metadata,
      );
      uploaded.add(video);
      byRange[prepared.need.range] = video;
    }
    report(PublishFlowStage.uploadingVideo, 0.72);
    try {
      await work.cleanup();
    } catch (_) {
      // The send's final cleanup retries without repeating any upload.
    }
    ensureOwned();

    // As with the whole clip, an earlier receipt keeps its cover key: its
    // requests may already carry it.
    var coverImageS3Key = receipt?.coverImageS3Key;
    if (receipt == null && _coverResult != null) {
      final cover =
          await _readCoverForUpload(videoFile: sourceFile, fileName: fileName);
      ensureOwned();
      _updateChannelTrimState(() => _successMessage = 'กำลังอัปโหลดหน้าปก...');
      report(PublishFlowStage.uploadingCover, 0.8);
      final coverLease = cover.retainTemporaryFiles();
      try {
        final coverUpload = await createAndUploadFileWithRetry(
          request: CreateUploadRequest(
            fileName: 'postdee-cover.jpg',
            contentType: 'image/jpeg',
            sizeBytes: cover.imageFile.lengthSync(),
            width: 1080,
            height: 1920,
          ),
          file: cover.imageFile,
          createUpload: createUpload,
          uploadFile: uploadVideoFile,
        );
        coverImageS3Key = coverUpload.videoS3Key;
      } finally {
        await coverLease?.release();
      }
    }

    // Every upload is kept before the server may accept a post, so a retry
    // or a reopened draft reuses them instead of uploading again.
    ensureOwned();
    _activeDraftUploadedMedia = receipt == null
        ? PublishDraftUploadedMedia.fromVideos(
            mediaContentFingerprint: mediaContentFingerprint,
            coverImageS3Key: coverImageS3Key,
            videos: uploaded)
        : receipt.withVideos(uploaded);
    final saved =
        await _persistCurrentDraftWhileLocked(showSavedMessage: false);
    ensureOwned();
    final savedKeys = {
      for (final video in saved?.uploadedMedia?.videos ?? const [])
        video.videoS3Key
    };
    if (saved?.uploadedMedia?.mediaContentFingerprint !=
            mediaContentFingerprint ||
        !uploaded.every((video) => savedKeys.contains(video.videoS3Key))) {
      throw const PublishDraftValidationException(
          'บันทึกข้อมูลอัปโหลดไม่สำเร็จ กรุณาลองใหม่');
    }
    return (
      files: {
        ...assignment.reused,
        for (final need in needed)
          for (final platform in need.platforms) platform: byRange[need.range]!,
      },
      coverImageS3Key: coverImageS3Key,
      settings: requestSettings,
      uploaded: true,
      appliedWatermark: applyWatermark,
    );
  }
}
