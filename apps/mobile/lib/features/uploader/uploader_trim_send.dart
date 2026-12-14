part of 'uploader_screen.dart';

/// What one post request carries for its video: its main file and the own
/// copy of that file for destinations that cannot take it.
typedef _PostMedia = ({
  String videoS3Key,
  String? mediaContentFingerprint,
  int? coverFrameTimeMs,
  Map<String, String> platformVideoS3Keys,
});

/// Temporary files of one trimmed send. The send's `finally` deletes them.
class _TrimSendWork {
  ClipSegmentBatchResult? segments;
  final List<TikTokPreparedVideoResult> prepared = [];

  /// This send's prepared files while some are still to be uploaded: a
  /// failure then keeps them for "Try again" (see [_KeptPublishPreparation]).
  _KeptPublishPreparation? keep;

  /// Hands [kept]'s files over to the screen, so [cleanup] leaves them.
  void release(_KeptPublishPreparation kept) {
    prepared.removeWhere(kept.prepared.contains);
    if (identical(segments, kept.segments)) segments = null;
    keep = null;
  }

  /// Tries every file before reporting the first failure.
  Future<void> cleanup() async {
    Object? failure;
    for (final video in List.of(prepared)) {
      try {
        // A passthrough result that is its input (a cut or the clip) deletes
        // nothing; a remuxed copy removes only its own folder.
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

  /// Set when [file] was replaced by TikTok's file or a remuxed copy.
  int? sizeBytes;

  /// The upload content type of [file]'s real container.
  String contentType = 'video/mp4';

  /// [file] is a new encode by the send's preparation, not the clip's or the
  /// cut's own streams.
  bool reencoded = false;

  /// The own copy of this file for destinations that cannot take it.
  List<_PublishCopy> copies = const [];
}

const _trimMediaPlatforms = {
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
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
    final ranges = _channelTrimSendRangesFor(platforms);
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
      platformVideoS3Keys: video.platformVideoS3Keys,
    );
  }

  /// True when [video] holds a file [platform] takes (its own copy when it
  /// has one, else the file itself) under the same rule that accepted the
  /// file when it was made. A file never measured counts as kept here, as
  /// before per-destination files: the reuse check below then stops the
  /// send instead of silently making a different file set.
  bool _trimVideoServes(
      SocialPlatform platform, PublishDraftUploadedVideo video) {
    final media = _trimVideoMediaFor(platform, video);
    return (media == null && _trimMediaPlatforms.contains(platform)) ||
        _publishFileServes(platform, media);
  }

  PublishMediaMetadata? _trimVideoMediaFor(
      SocialPlatform platform, PublishDraftUploadedVideo video) {
    final copyKey = video.platformVideoS3Keys[platform.apiValue];
    return copyKey == null
        ? video.videoMetadata
        : video.platformVideoMetadata[copyKey];
  }

  /// Each channel's file in [receipt] for a recovery lookup, or null when
  /// [draft] has nothing trimmed. A channel without a file was never sent.
  Map<SocialPlatform, PublishDraftUploadedVideo>? _trimRecoveryFiles({
    required PublishDraft draft,
    required PublishDraftUploadedMedia receipt,
    required Set<SocialPlatform> platforms,
  }) {
    if (!_channelTrimAvailable) return null;
    final ranges = _channelTrimSendRangesFor(platforms,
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
                    platform: platform,
                    range: ranges[platform],
                    accepts: (video) => _trimVideoServes(platform, video)) ??
                channelTrimReceiptVideo(receipt,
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
      })> _prepareTrimmedSend({
    required _TrimSendWork work,
    _PublishPreparationOwner? keepOwner,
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
    required bool tikTokDirect,
    required int tikTokMaxDurationSeconds,
    required String caption,
    required PlatformPublishSettings settings,
    required _PublishProgressReport report,
    required void Function() ensureOwned,
    required bool Function() isCancelled,
    required bool Function() cancelRequested,
  }) async {
    var requestSettings = settings;
    // A channel reuses an uploaded file unless that file (or its own copy)
    // truly cannot go to the channel; then its part is made again.
    var assignment = assignChannelTrimFiles(
        platforms: platforms,
        ranges: ranges,
        receipt: receipt,
        accepts: _trimVideoServes);
    if (combined &&
        assignment.reused.isNotEmpty &&
        assignment.needed.isNotEmpty) {
      // One combined post carries one file set, so its channels never split
      // between a saved file and a new one: they are made again together.
      // Different parts still need more than one file and stop below.
      assignment =
          assignChannelTrimFiles(platforms: platforms, ranges: ranges);
    }
    final distinctFiles = {
          for (final video in assignment.reused.values) video.videoS3Key
        }.length +
        assignment.needed.length;
    if (combined && distinctFiles > 1) {
      // One combined request carries one file. The uploads were made for a
      // combined post, which may already have reached the server under this
      // draft's request id; per-channel posts could send a channel twice.
      throw const ApiException(
          'ร่างนี้เปลี่ยนไปจากที่เคยส่ง ร่างยังอยู่ในเครื่อง ตรวจช่องทางก่อนส่งอีกครั้ง',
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
      for (final platform in group.value) {
        final media = _trimVideoMediaFor(platform, video);
        final problem = validatePlatformPublishPreflight(
            selectedPlatforms: {platform},
            caption: caption,
            platformCaptions: platformCaptions,
            media: media,
            requireMedia: true);
        if (problem != null) {
          throw ApiException(
              media == null
                  ? 'ร่างนี้มีการอัปโหลดครั้งก่อนที่ยังไม่เสร็จ '
                      'ร่างยังอยู่ ดูรายการโพสต์ก่อนส่งอีกครั้ง จะได้ไม่โพสต์ซ้ำ'
                  : problem.message,
              statusCode: 400,
              code: problem.code);
        }
      }
    }
    final reusedTikTok = assignment.reused[SocialPlatform.tiktok];
    if (tikTokDirect && reusedTikTok != null) {
      requestSettings = requestSettings.copyWith(
          tiktokVideoDurationSeconds: reusedTikTok.videoDurationSeconds);
    }

    final needed = assignment.needed;
    // Files a failed attempt made for these same parts are sent again as
    // they are; any other kept set is deleted before anything is made.
    final keepKey = needed.isEmpty
        ? null
        : _publishPreparationKey(
            owner: keepOwner,
            source: sourceFile,
            sourceFingerprint: mediaContentFingerprint,
            sourceName: fileName,
            tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
            files: _trimPreparationFiles(needed,
                width: width,
                height: height,
                displayWidth: draft.videoWidth,
                displayHeight: draft.videoHeight,
                fit: draft.pictureFit));
    final reused = await _takeKeptPublishPreparation(keepKey,
        report: report, isCancelled: isCancelled);
    if (needed.isEmpty) {
      return (
        files: Map<SocialPlatform, PublishDraftUploadedVideo>.of(
            assignment.reused),
        coverImageS3Key: receipt?.coverImageS3Key,
        settings: requestSettings,
        uploaded: false,
      );
    }

    // The cuts (one render together) and each needed file (one render until
    // its files are planned) share the bar's render part.
    final renderBudget = PublishRenderBudget()
      ..expect(reused != null
          ? 0
          : (needed.any((need) => need.range != null) ? 1 : 0) +
              needed.length);
    if (reused != null) {
      // Nothing is cut or rendered again, so the bar passes the render part.
      work
        ..segments = reused.segments
        ..keep = reused
        ..prepared.addAll(reused.prepared);
      _noteHdrToneMapSkipped(reused.hdrToneMapSkipped);
      report(PublishFlowStage.preparing, PublishProgressBudget.rendersEnd);
      final tikTok = reused.tikTok;
      if (tikTokDirect && tikTok != null) {
        requestSettings = requestSettings.copyWith(
            tiktokVideoDurationSeconds: tikTok.seconds);
        await _revalidateTikTokDirect(requestSettings, validateDuration: true);
      }
      ensureOwned();
    }

    final made = reused != null
        ? (files: <_TrimPreparedFile>[...?reused.trimFiles], tikTok: null)
        : await _makeTrimSendFiles(
            work: work,
            needed: needed,
            sourceFile: sourceFile,
            fileName: fileName,
            width: width,
            height: height,
            displayWidth: draft.videoWidth,
            displayHeight: draft.videoHeight,
            fit: draft.pictureFit,
            tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
            renderBudget: renderBudget,
            report: report,
            ensureOwned: ensureOwned,
            isCancelled: isCancelled,
            cancelRequested: cancelRequested,
            check: (platform, media) {
              final problem = validatePlatformPublishPreflight(
                  selectedPlatforms: {platform},
                  caption: caption,
                  platformCaptions: platformCaptions,
                  media: media,
                  requireMedia: true);
              if (problem != null) {
                throw ApiException(problem.message,
                    statusCode: 400, code: problem.code);
              }
            },
            afterTikTok: (result) async {
              if (!tikTokDirect) return;
              requestSettings = requestSettings.copyWith(
                  tiktokVideoDurationSeconds: result.durationSeconds);
              await _revalidateTikTokDirect(requestSettings,
                  validateDuration: true);
            },
          );
    final files = made.files;
    // Until every file is uploaded, a failure keeps them for a retry.
    work.keep ??= _KeptPublishPreparation.of(
        key: keepKey,
        prepared: work.prepared,
        segments: work.segments,
        trimFiles: files,
        tikTok: made.tikTok);

    final rawCreateUpload = widget.createUpload ?? _apiClient.createUpload;
    Future<UploadResult> createUpload(CreateUploadRequest request) async {
      ensureOwned();
      final result = await rawCreateUpload(request);
      ensureOwned();
      return result;
    }

    Future<void> uploadVideoFile(UploadResult upload, File file,
        {UploadProgressCallback? onProgress,
        UploadRetryCallback? onRetry}) async {
      ensureOwned();
      await _sendPublishFile(upload, file,
          isCancelled: cancelRequested,
          onProgress: onProgress,
          onRetry: onRetry);
      ensureOwned();
    }

    // Every file and own copy of the send move the bar by their bytes.
    final uploadMeter = _publishUploadMeter(report, [
      for (final prepared in files) ...[
        _publishUploadBytes(prepared.file, prepared.sizeBytes),
        for (final copy in prepared.copies)
          _publishUploadBytes(copy.video.file, copy.video.sizeBytes),
      ],
    ]);
    final uploaded = <PublishDraftUploadedVideo>[];
    final byRange = <ChannelTrimRange?, PublishDraftUploadedVideo>{};
    for (var index = 0; index < files.length; index++) {
      final prepared = files[index];
      uploadMeter
          .beginFile(_publishUploadBytes(prepared.file, prepared.sizeBytes));
      final upload = await createAndUploadFileWithRetry(
        request: CreateUploadRequest(
          fileName: prepared.fileName,
          contentType: prepared.contentType,
          sizeBytes: prepared.sizeBytes ??
              (prepared.need.range == null && prepared.preparationPolicy == null
                  ? sizeBytes
                  : prepared.file.lengthSync()),
          width: prepared.width,
          height: prepared.height,
        ),
        file: prepared.file,
        createUpload: createUpload,
        uploadFile: (upload, file) => uploadVideoFile(upload, file,
            onProgress: uploadMeter.progress, onRetry: uploadMeter.retryPart),
        onRetry: () {
          uploadMeter.restartFile();
          _updateChannelTrimState(
              () => _successMessage = publishUploadLinkExpiredNote);
        },
      );
      uploadMeter.endFile();
      ensureOwned();
      final copies = await _uploadPublishCopies(prepared.copies,
          createUpload: createUpload,
          uploadFile: uploadVideoFile,
          temporaries: work.prepared,
          ensureOwned: ensureOwned,
          meter: uploadMeter,
          keepUntilAllSent: work.keep != null);
      final video = PublishDraftUploadedVideo(
        range: prepared.need.range,
        videoS3Key: upload.videoS3Key,
        videoPreparationPolicy: prepared.preparationPolicy,
        videoDurationSeconds: prepared.durationSeconds,
        videoMetadata: prepared.metadata,
        platformVideoS3Keys: copies.keys,
        platformVideoMetadata: copies.metadata,
      );
      uploaded.add(video);
      byRange[prepared.need.range] = video;
    }
    // Every file is uploaded; the receipt saved below covers a retry.
    work.keep = null;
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
      report(PublishFlowStage.uploadingCover,
          PublishProgressBudget.uploadingCover);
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
    final savedVideos = {
      for (final video in saved?.uploadedMedia?.videos ?? const [])
        video.videoS3Key: video
    };
    if (saved?.uploadedMedia?.mediaContentFingerprint !=
            mediaContentFingerprint ||
        !uploaded.every((video) =>
            savedVideos.containsKey(video.videoS3Key) &&
            mapEquals(savedVideos[video.videoS3Key]!.platformVideoS3Keys,
                video.platformVideoS3Keys))) {
      throw const PublishDraftValidationException(
          'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่');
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
    );
  }

  /// Makes [needed]'s files from [sourceFile] without uploading anything:
  /// the trimmed parts are cut together (one render of [renderBudget]),
  /// then each file is prepared for its own channels as a whole clip is.
  /// Every file made is added to [work] as soon as it exists, so the
  /// caller's cleanup removes it. [check] sees each channel with the file it
  /// will receive; [afterTikTok] sees TikTok's prepared file. The send and
  /// the files made ahead of it ([_UploaderEarlyRender]) both use this, so
  /// both make the same files from the same inputs. Without [showStatus]
  /// the render lines go only to [report]; without [noteToneMapSkips] a
  /// file made without the HDR-to-SDR conversion is noted when a send uses
  /// it instead.
  Future<({List<_TrimPreparedFile> files, ({double? seconds})? tikTok})>
      _makeTrimSendFiles({
    required _TrimSendWork work,
    required List<ChannelTrimSendFile> needed,
    required File sourceFile,
    required String fileName,
    required int? width,
    required int? height,
    required int? displayWidth,
    required int? displayHeight,
    required PublishPictureFit fit,
    required int tikTokMaxDurationSeconds,
    required PublishRenderBudget renderBudget,
    required _PublishProgressReport report,
    required void Function() ensureOwned,
    required bool Function() isCancelled,
    required bool Function() cancelRequested,
    required void Function(SocialPlatform platform, PublishMediaMetadata? media)
        check,
    Future<void> Function(TikTokPreparedVideoResult prepared)? afterTikTok,
    bool showStatus = true,
    bool noteToneMapSkips = true,
  }) async {
    final files = <_TrimPreparedFile>[
      for (final need in needed)
        if (need.range == null)
          _TrimPreparedFile(need, file: sourceFile, fileName: fileName)
            ..width = width
            ..height = height,
    ];
    final cuts = needed.where((need) => need.range != null).toList();
    if (cuts.isNotEmpty) {
      ensureOwned();
      // The clip read as each part's own preparation reads it decides which
      // parts may be copied or made on the video hardware.
      PublishMediaMetadata? baseMedia;
      try {
        baseMedia = await (widget.probePublishMedia ??
            const FfmpegPublishMediaProbe().call)(sourceFile);
      } catch (_) {
        // Unread: every part is FFmpeg's, as before.
      }
      ensureOwned();
      final cutPlan = ChannelTrimCutPlan(
        cuts: cuts,
        ruleFor: (platform) => _channelTrimRule(platform,
            tikTokMaxDurationSeconds: tikTokMaxDurationSeconds)!,
        source: baseMedia,
        displayWidth: displayWidth,
        displayHeight: displayHeight,
      );
      final segmentRanges = cutPlan.ranges;
      // Clip split's fast engine, held to the plan's choices.
      final segment = widget.segmentClip ?? channelTrimClipSegmenter().call;
      // The cuts' percent, as the preparation shows its own.
      final slice = renderBudget.next();
      final progress = _renderProgress('กำลังตัดคลิป...',
          stage: PublishFlowStage.preparing,
          start: slice.start,
          span: slice.span,
          report: report,
          showStatus: showStatus,
          longClip: segmentRanges.fold<double>(
                  0,
                  (sum, range) =>
                      sum + (range.endSeconds - range.startSeconds)) >
              _longPreparationClipSeconds);
      final ClipSegmentBatchResult batch;
      try {
        batch = await segment(ClipSegmentRequest(
          inputFile: sourceFile,
          fileName: fileName,
          ranges: segmentRanges,
          isCancelled: isCancelled,
          onPartProgress: (update) =>
              progress.onProgress(update.overallFraction),
          // The upright size the seller sees, as clip split passes it.
          displayWidth: displayWidth,
          displayHeight: displayHeight,
          // Each part is prepared for its channels as an untrimmed clip is,
          // but is not rewritten with its index at the front as the clip is.
          copyAtSourceRate: true,
          indexAtFront: true,
          acceptsFastPart: cutPlan.acceptsFastPart,
        ));
      } on ClipSegmentException catch (error) {
        if (error.isCancelled || cancelRequested()) {
          throw const _PublishCancelledException();
        }
        ensureOwned();
        throw ApiException(error.message,
            statusCode: 400, code: 'PUBLISH_TRIM_FAILED');
      } catch (_) {
        // The fast engine can fail before its own checks start (no work
        // folder); FFmpeg reported every failure as its own.
        if (cancelRequested()) throw const _PublishCancelledException();
        ensureOwned();
        throw const ApiException(
            'ตัดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่',
            statusCode: 400,
            code: 'PUBLISH_TRIM_FAILED');
      } finally {
        progress.close();
      }
      work.segments = batch;
      if (noteToneMapSkips) _noteHdrToneMapSkipped(batch.hdrToneMapSkipped);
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

    // Each file is planned for its own channels, with the file (the clip or
    // its cut) as the source: TikTok's rules for TikTok's file, and the own
    // copy of a channel the file does not suit, made from that same file (a
    // padded 9:16 for a landscape part sent to Facebook or YouTube, a
    // 1080p-class copy for Instagram). Each outgoing file is measured and
    // checked before any upload.
    ({double? seconds})? preparedTikTok;
    for (final prepared in files) {
      final need = prepared.need;
      final publishFiles = await _preparePublishFiles(
        source: prepared.file,
        sourceName: prepared.fileName,
        // The whole clip is the seller's original, which may be a MOV: it is
        // remuxed, or sent in its own container when that fails. A cut is an
        // MP4 this app wrote.
        sourceIsOriginal: need.range == null,
        // Every part fills from the whole clip's picture, so the parts agree.
        pictureFrom: sourceFile,
        planned: need.platforms,
        sent: need.platforms,
        fit: fit,
        prepareTikTok: need.needsTikTokPreparation,
        tikTokMaxDurationSeconds: tikTokMaxDurationSeconds,
        temporaries: work.prepared,
        report: report,
        budget: renderBudget,
        ensureOwned: ensureOwned,
        isCancelled: isCancelled,
        check: check,
        afterTikTok: (result) async {
          preparedTikTok = (seconds: result.durationSeconds);
          await afterTikTok?.call(result);
        },
        noteToneMapSkips: noteToneMapSkips,
        showStatus: showStatus,
      );
      if (publishFiles.mainUnsupported) {
        throw const TikTokVideoPreparationException(
            'วิดีโอมีสัดส่วนกว้างหรือสูงเกินไป จึงปรับขนาดให้ TikTok รับไม่ได้ กรุณาเลือกวิดีโอใหม่');
      }
      final tikTok = publishFiles.tikTok;
      if (publishFiles.mainSizeBytes != null) {
        prepared
          ..file = publishFiles.mainFile
          ..fileName = publishFiles.mainFileName
          ..sizeBytes = publishFiles.mainSizeBytes
          ..width = publishFiles.mainWidth ?? prepared.width
          ..height = publishFiles.mainHeight ?? prepared.height;
      }
      if (tikTok != null) {
        prepared
          ..preparationPolicy = tikTok.videoPreparationPolicy
          ..durationSeconds = tikTok.durationSeconds;
      }
      prepared
        ..contentType = publishFiles.mainContentType
        ..reencoded = publishFiles.mainReencoded
        ..metadata = publishFiles.mainMedia
        ..durationSeconds ??= publishFiles.mainMedia?.durationSeconds
        ..copies = publishFiles.copies;
    }
    return (files: files, tikTok: preparedTikTok);
  }
}
