part of 'uploader_screen.dart';

/// One destination's own copy of a file: a padded 9:16 or a 1080p-class
/// copy for the [platforms] that cannot take main.
class _PublishCopy {
  const _PublishCopy(this.platforms, this.video, this.media);

  final List<SocialPlatform> platforms;
  final TikTokPreparedVideoResult video;

  /// The copy's measured metadata, checked against each of [platforms].
  final PublishMediaMetadata media;
}

/// The files one source becomes for its destinations.
class _PublishFiles {
  _PublishFiles({
    required this.mainFile,
    required this.mainFileName,
    required this.mainContentType,
  });

  /// What `videoS3Key` uploads: TikTok's prepared file, the remuxed copy
  /// of the source, or the source.
  File mainFile;
  String mainFileName;

  /// Set when [mainFile] is not the source: its size and upright size.
  /// A size is null when the preparer could not measure it.
  int? mainSizeBytes;
  int? mainWidth;
  int? mainHeight;

  /// The upload content type of [mainFile]'s real container: a MOV the
  /// remux could not rewrite stays `video/quicktime`.
  String mainContentType;

  /// TikTok's preparation of main; null when main is the source untouched.
  TikTokPreparedVideoResult? tikTok;

  /// Main's measured metadata; null when nothing checks main's media.
  PublishMediaMetadata? mainMedia;

  /// No uniform size fits TikTok, so nothing was prepared.
  bool mainUnsupported = false;
  final List<_PublishCopy> copies = [];
}

/// Reports one publishing stage; [detail] is that stage's own line, such as
/// a render's percent.
typedef _PublishProgressReport = void
    Function(PublishFlowStage stage, double fraction, {String? detail});

/// Clips longer than this may take minutes to prepare on a phone.
const _longPreparationClipSeconds = 120;

const _publishMediaUnverifiedMessage =
    'อ่านรายละเอียดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือเลือกคลิปอีกครั้ง';

/// A file PostDee made does not suit a destination it was made for.
const _publishVideoUnsuitableMessage =
    'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ';

/// Turns one source file into the files its destinations receive, for the
/// whole-clip send and for each trimmed part alike.
extension _UploaderPublishFiles on _UploaderScreenState {
  /// Measures [source], plans with [planned] (TikTok's main is prepared when
  /// [prepareTikTok]), prepares main, then the own copy of every destination
  /// in [sent] that cannot take main, all from [source], so a watermark or a
  /// trimmed part carries into every file. Without TikTok, main is [source]
  /// untouched; when [source] is the seller's original ([sourceIsOriginal])
  /// it is only rewritten as an MP4 with its index at the front (a stream
  /// copy), or sent as it is if that fails. [check] sees each destination of
  /// [sent] with the metadata of the file it will receive. Every prepared
  /// result is added to [temporaries] as soon as it exists, so the caller's
  /// cleanup removes it. Nothing is uploaded.
  Future<_PublishFiles> _preparePublishFiles({
    required File source,
    required String sourceName,
    required bool sourceIsOriginal,
    required Set<SocialPlatform> planned,
    required Set<SocialPlatform> sent,
    required bool prepareTikTok,
    required int? tikTokMaxDurationSeconds,
    required List<TikTokPreparedVideoResult> temporaries,
    required _PublishProgressReport report,
    required void Function() ensureOwned,
    required bool Function() isCancelled,
    required void Function(SocialPlatform platform, PublishMediaMetadata? media)
        check,
    Future<void> Function(TikTokPreparedVideoResult prepared)? afterTikTok,
  }) async {
    final probe =
        widget.probePublishMedia ?? const FfmpegPublishMediaProbe().call;
    Future<PublishMediaMetadata> measure(File file) async {
      try {
        return await probe(file);
      } catch (_) {
        ensureOwned();
        throw const ApiException(_publishMediaUnverifiedMessage,
            statusCode: 400, code: 'PUBLISH_MEDIA_UNVERIFIED');
      }
    }

    // The destination's own checks, then the same rule a later retry uses
    // to reuse the saved file, so a file sent once is never refused then.
    void accept(SocialPlatform platform, PublishMediaMetadata? media) {
      check(platform, media);
      if (!_publishFileServes(platform, media)) {
        throw const ApiException(_publishVideoUnsuitableMessage,
            statusCode: 400, code: 'PUBLISH_VIDEO_UNSUITABLE');
      }
    }

    // TikTok alone may go on without a reading: its preparer measures the
    // clip itself, as before.
    final checksMedia = sent.any(_hasPublishMediaRules);
    PublishMediaMetadata? sourceMedia;
    if (checksMedia || prepareTikTok) {
      ensureOwned();
      if (checksMedia) {
        sourceMedia = await measure(source);
      } else {
        try {
          sourceMedia = await probe(source);
        } catch (_) {
          sourceMedia = null;
        }
      }
      ensureOwned();
    }
    final videoSource = sourceMedia == null
        ? null
        : PublishVideoSource.fromMediaMetadata(sourceMedia);
    if (videoSource == null && checksMedia) {
      for (final platform in SocialPlatform.values.where(sent.contains)) {
        check(platform, sourceMedia);
      }
      throw const ApiException(_publishMediaUnverifiedMessage,
          statusCode: 400, code: 'PUBLISH_MEDIA_UNVERIFIED');
    }
    final plan = videoSource == null
        ? null
        : planPublishVideos(
            source: videoSource,
            platforms: planned,
            mainMustBePrepared: prepareTikTok);
    final files = _PublishFiles(
      mainFile: source,
      mainFileName: sourceName,
      // The source's own container until a prepared file replaces it.
      mainContentType: publishVideoContentType(
          container: sourceMedia?.container ?? publishRenderedContainer,
          majorBrand: null,
          fileName: sourceName),
    );
    if (plan != null && plan.mainUnsupported) {
      return files..mainUnsupported = true;
    }
    PublishVideoVariant fileFor(SocialPlatform platform) =>
        plan?.platformVariants[platform] ?? PublishVideoVariant.main;
    List<SocialPlatform> sentWith(PublishVideoVariant variant) => [
          for (final platform in SocialPlatform.values)
            if (sent.contains(platform) && fileFor(platform) == variant)
              platform
        ];

    final prepare =
        widget.prepareTikTokVideo ?? FfmpegTikTokVideoPreparer().call;
    final longClip =
        (sourceMedia?.durationSeconds ?? 0) > _longPreparationClipSeconds;

    // One render's progress: its percent in the form and on the publishing
    // screen, the bar moving within [start, start + span]. A late callback
    // after the render finished changes nothing.
    ({void Function(double fraction) onProgress, void Function() close})
        preparation(String base, double start, double span) {
      var open = true;
      var shown = -1;
      void show(int? percent) {
        final text = _preparationProgressMessage(base,
            percent: percent, longClip: longClip);
        _updatePublishFilesState(() => _successMessage = text);
        report(PublishFlowStage.preparing, start + span * (percent ?? 0) / 100,
            detail: text);
      }

      show(null);
      return (
        onProgress: (fraction) {
          if (!open || !fraction.isFinite) return;
          final percent = (fraction.clamp(0.0, 1.0) * 100).floor();
          if (percent == shown) return;
          shown = percent;
          show(percent);
        },
        close: () => open = false,
      );
    }

    if (prepareTikTok) {
      ensureOwned();
      final progress = preparation('กำลังเตรียมวิดีโอ...', 0.42, 0.02);
      final TikTokPreparedVideoResult prepared;
      try {
        prepared = await prepare(TikTokVideoPreparationRequest(
          inputFile: source,
          fileName: sourceName,
          isCancelled: isCancelled,
          maxDurationSeconds: tikTokMaxDurationSeconds,
          spec: plan?.main,
          allowPassthrough: plan?.mainMayPassThrough ?? true,
          onProgress: progress.onProgress,
        ));
      } finally {
        progress.close();
      }
      temporaries.add(prepared);
      files.tikTok = prepared;
      ensureOwned();
      if (prepared.videoPreparationPolicy != tikTokVideoPreparationPolicy) {
        throw const TikTokVideoPreparationException(
            'วิดีโอ TikTok ยังไม่ผ่านการตรวจ จึงหยุดก่อนอัปโหลด');
      }
      files
        ..mainFile = prepared.file
        ..mainFileName = prepared.fileName
        ..mainSizeBytes = prepared.sizeBytes
        ..mainWidth = prepared.width
        ..mainHeight = prepared.height
        ..mainContentType = prepared.contentType;
      await afterTikTok?.call(prepared);
      ensureOwned();
    } else if (sourceIsOriginal &&
        (widget.prepareTikTokVideo != null ||
            Platform.isAndroid ||
            Platform.isIOS)) {
      // The original may be a MOV or keep its index at the end. Only the
      // phone engine can copy it; elsewhere it would return the original.
      ensureOwned();
      final progress = preparation('กำลังเตรียมวิดีโอ...', 0.42, 0.02);
      final TikTokPreparedVideoResult remuxed;
      try {
        remuxed = await prepare(TikTokVideoPreparationRequest(
          inputFile: source,
          fileName: sourceName,
          isCancelled: isCancelled,
          remuxOnly: true,
          onProgress: progress.onProgress,
        ));
      } finally {
        progress.close();
      }
      temporaries.add(remuxed);
      ensureOwned();
      files
        ..mainFile = remuxed.file
        ..mainFileName = remuxed.fileName
        ..mainSizeBytes = remuxed.sizeBytes
        // The fallback is the original itself, in its own container.
        ..mainContentType = remuxed.contentType
        // An unmeasured fallback reports no size; the caller keeps its own.
        ..mainWidth = remuxed.width > 0 ? remuxed.width : null
        ..mainHeight = remuxed.height > 0 ? remuxed.height : null;
    }

    // Each destination is checked against the exact file it will receive.
    final tikTok = files.tikTok;
    final mainPlatforms = sentWith(PublishVideoVariant.main);
    if (tikTok == null || tikTok.isPassthrough) {
      files.mainMedia = sourceMedia;
    } else if (mainPlatforms.any(_hasPublishMediaRules)) {
      files.mainMedia = await measure(files.mainFile);
      ensureOwned();
    }
    for (final platform in mainPlatforms) {
      accept(platform, files.mainMedia);
    }

    // Copies for destinations of [planned] outside [sent] (sent earlier)
    // are not made again.
    for (final variant
        in plan?.extraVariants ?? const <PublishVideoVariant>[]) {
      final platforms = sentWith(variant);
      if (platforms.isEmpty) continue;
      ensureOwned();
      final progress = preparation(
          _platformVideoProgressMessage('เตรียม', platforms),
          0.44 + files.copies.length * 0.02,
          0.02);
      final TikTokPreparedVideoResult prepared;
      try {
        prepared = await prepare(TikTokVideoPreparationRequest(
          inputFile: source,
          fileName: sourceName,
          isCancelled: isCancelled,
          spec: plan!.specFor(variant),
          allowPassthrough: false,
          onProgress: progress.onProgress,
        ));
      } finally {
        progress.close();
      }
      temporaries.add(prepared);
      ensureOwned();
      final media = await measure(prepared.file);
      ensureOwned();
      for (final platform in platforms) {
        accept(platform, media);
      }
      files.copies.add(_PublishCopy(platforms, prepared, media));
    }
    return files;
  }

  /// Uploads every copy in [copies] after its main file. Returns each
  /// destination's copy key and each key's metadata. A copy's temporary
  /// files go once it is uploaded; [temporaries] keeps any that could not.
  Future<
      ({
        Map<String, String> keys,
        Map<String, PublishMediaMetadata> metadata,
      })> _uploadPublishCopies(
    List<_PublishCopy> copies, {
    required Future<UploadResult> Function(CreateUploadRequest request)
        createUpload,
    required Future<void> Function(UploadResult upload, File file) uploadFile,
    required List<TikTokPreparedVideoResult> temporaries,
    required void Function() ensureOwned,
    required _PublishProgressReport report,
    required double startFraction,
    required double endFraction,
  }) async {
    final keys = <String, String>{};
    final metadata = <String, PublishMediaMetadata>{};
    for (var index = 0; index < copies.length; index++) {
      final copy = copies[index];
      ensureOwned();
      _updatePublishFilesState(() => _successMessage =
          _platformVideoProgressMessage('อัปโหลด', copy.platforms));
      final video = copy.video;
      final upload = await createAndUploadFileWithRetry(
        request: CreateUploadRequest(
          fileName: video.fileName,
          contentType: video.contentType,
          sizeBytes: video.sizeBytes,
          width: video.width,
          height: video.height,
        ),
        file: video.file,
        createUpload: createUpload,
        uploadFile: uploadFile,
        onRetry: () {
          report(PublishFlowStage.retryingUpload, startFraction);
          _updatePublishFilesState(
              () => _successMessage = 'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...');
        },
      );
      ensureOwned();
      for (final platform in copy.platforms) {
        keys[platform.apiValue] = upload.videoS3Key;
      }
      metadata[upload.videoS3Key] = copy.media;
      report(
          PublishFlowStage.uploadingVideo,
          startFraction +
              (endFraction - startFraction) * (index + 1) / copies.length);
      try {
        await _cleanupPreparedVideo(video);
        temporaries.remove(video);
      } catch (_) {
        // The final cleanup retries without repeating the remote upload.
      }
    }
    return (keys: Map<String, String>.unmodifiable(keys), metadata: metadata);
  }
}
