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
  _PublishFiles({required this.mainFile, required this.mainFileName});

  /// What `videoS3Key` uploads: TikTok's prepared file, or the source.
  File mainFile;
  String mainFileName;

  /// TikTok's preparation of main; null when main is the source untouched.
  TikTokPreparedVideoResult? tikTok;

  /// Main's measured metadata; null when nothing checks main's media.
  PublishMediaMetadata? mainMedia;

  /// No uniform size fits TikTok, so nothing was prepared.
  bool mainUnsupported = false;
  final List<_PublishCopy> copies = [];
}

const _publishMediaUnverifiedMessage =
    'อ่านรายละเอียดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือเลือกคลิปอีกครั้ง';

/// Turns one source file into the files its destinations receive, for the
/// whole-clip send and for each trimmed part alike.
extension _UploaderPublishFiles on _UploaderScreenState {
  /// Measures [source], plans with [planned] (TikTok's main is prepared when
  /// [prepareTikTok]), prepares main, then the own copy of every destination
  /// in [sent] that cannot take main, all from [source], so a watermark or a
  /// trimmed part carries into every file. [check] sees each destination of
  /// [sent] with the metadata of the file it will receive. Every prepared
  /// result is added to [temporaries] as soon as it exists, so the caller's
  /// cleanup removes it. Nothing is uploaded.
  Future<_PublishFiles> _preparePublishFiles({
    required File source,
    required String sourceName,
    required Set<SocialPlatform> planned,
    required Set<SocialPlatform> sent,
    required bool prepareTikTok,
    required int? tikTokMaxDurationSeconds,
    required List<TikTokPreparedVideoResult> temporaries,
    required void Function(PublishFlowStage stage, double fraction) report,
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
    final files = _PublishFiles(mainFile: source, mainFileName: sourceName);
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
    if (prepareTikTok) {
      ensureOwned();
      _updatePublishFilesState(() => _successMessage = 'กำลังเตรียมวิดีโอ...');
      report(PublishFlowStage.preparing, 0.42);
      final prepared = await prepare(TikTokVideoPreparationRequest(
        inputFile: source,
        fileName: sourceName,
        isCancelled: isCancelled,
        maxDurationSeconds: tikTokMaxDurationSeconds,
        spec: plan?.main,
        allowPassthrough: plan?.mainMayPassThrough ?? true,
      ));
      temporaries.add(prepared);
      files.tikTok = prepared;
      ensureOwned();
      if (prepared.videoPreparationPolicy != tikTokVideoPreparationPolicy) {
        throw const TikTokVideoPreparationException(
            'วิดีโอ TikTok ยังไม่ผ่านการตรวจ จึงหยุดก่อนอัปโหลด');
      }
      files
        ..mainFile = prepared.file
        ..mainFileName = prepared.fileName;
      await afterTikTok?.call(prepared);
      ensureOwned();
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
      check(platform, files.mainMedia);
    }

    // Copies for destinations of [planned] outside [sent] (sent earlier)
    // are not made again.
    for (final variant
        in plan?.extraVariants ?? const <PublishVideoVariant>[]) {
      final platforms = sentWith(variant);
      if (platforms.isEmpty) continue;
      ensureOwned();
      _updatePublishFilesState(() =>
          _successMessage = _platformVideoProgressMessage('เตรียม', platforms));
      report(PublishFlowStage.preparing, 0.44 + files.copies.length * 0.02);
      final prepared = await prepare(TikTokVideoPreparationRequest(
        inputFile: source,
        fileName: sourceName,
        isCancelled: isCancelled,
        spec: plan!.specFor(variant),
        allowPassthrough: false,
      ));
      temporaries.add(prepared);
      ensureOwned();
      final media = await measure(prepared.file);
      ensureOwned();
      for (final platform in platforms) {
        check(platform, media);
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
    required void Function(PublishFlowStage stage, double fraction) report,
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
          contentType: 'video/mp4',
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
