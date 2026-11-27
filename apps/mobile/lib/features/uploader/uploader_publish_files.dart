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

  /// [mainFile] is a new encode, not the source's own streams, so it is
  /// measured instead of judged by the source's reading.
  bool mainReencoded = false;

  /// What the engine measured in a re-encoded [mainFile], when it did.
  PublishMediaMetadata? mainMeasured;

  /// No uniform size fits TikTok, so nothing was prepared.
  bool mainUnsupported = false;
  final List<_PublishCopy> copies = [];
}

/// Reports one publishing stage; [detail] is that stage's own line, such as
/// a render's percent. [followsBytes] marks an upload update, whose fraction
/// moves with the bytes sent.
typedef _PublishProgressReport = void Function(
    PublishFlowStage stage, double fraction,
    {String? detail, bool followsBytes});

/// Sends one file, reporting its bytes and the parts it sends again.
typedef _PublishFileUpload = Future<void> Function(
    UploadResult upload, File file,
    {UploadProgressCallback? onProgress, UploadRetryCallback? onRetry});

/// Clips longer than this may take minutes to prepare on a phone.
const _longPreparationClipSeconds = 120;

/// The main file's line: an HDR clip's colours are converted to SDR while it
/// is prepared, so its line says so (owner decision 2026-11-27).
const _mainPreparationProgress = 'กำลังเตรียมวิดีโอ...';
const _hdrMainPreparationProgress = 'กำลังเตรียมวิดีโอและปรับสี...';

const _publishMediaUnverifiedMessage =
    'อ่านรายละเอียดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่หรือเลือกคลิปอีกครั้ง';

/// A file PostDee made does not suit a destination it was made for.
const _publishVideoUnsuitableMessage =
    'เตรียมวิดีโอสำหรับช่องทางที่เลือกไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่บนอุปกรณ์ที่รองรับ';

/// Limits only, for a remux-only request (see
/// [TikTokVideoPreparationRequest.remuxOnly]): a fallback encode keeps
/// Instagram's file size, video rate and audio format. The engine ignores
/// its size, frame rate and bitrate values.
const _instagramRemuxLimits = PublishVideoEncodeSpec(
  variant: PublishVideoVariant.main,
  width: publishPortraitCanvasWidth,
  height: publishPortraitCanvasHeight,
  frameRate: 30,
  videoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
  audioSampleRate: publishCompactAudioSampleRate,
  audioChannels: publishCompactAudioChannels,
  maxFileBytes: instagramReelsMaxFileBytes,
  maxVideoBitsPerSecond: instagramReelsMaxVideoBitsPerSecond,
);

/// The video types the API accepts for a post upload.
const _publishUploadVideoTypes = {'video/mp4', 'video/quicktime'};

/// Main would go out in a container the API refuses (WebM, Matroska or an
/// unknown type the phone could not rewrite as MP4).
const _publishVideoFormatUnsupportedMessage =
    'ไฟล์วิดีโอนี้เป็นรูปแบบที่ยังโพสต์ไม่ได้ ยังไม่ได้อัปโหลด กรุณาเลือกวิดีโอ MP4 หรือ MOV';
const _publishVideoFormatUnsupportedCode = 'PUBLISH_VIDEO_FORMAT_UNSUPPORTED';

/// Every allowed render stayed above a hard limit (Instagram's video rate or
/// 300 MB, or the upload limit). When Instagram is in the send its limits
/// are the strict ones, so the line names it; otherwise it names no channel,
/// so it reads right whether or not TikTok was chosen.
const _instagramQualityLimitMessage =
    'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ Instagram รับได้ และเครื่องนี้ลดลงไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่ หรือเลือกวิดีโออื่นสำหรับ Instagram';
const _channelQualityLimitMessage =
    'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ช่องทางที่เลือกรับได้ และเครื่องนี้ลดลงไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่ หรือเลือกคลิปที่สั้นลง';

/// Turns one source file into the files its destinations receive, for the
/// whole-clip send and for each trimmed part alike.
extension _UploaderPublishFiles on _UploaderScreenState {
  /// One render's progress line ([base] with its percent, [step] and the
  /// long-clip note) in the form and on the publishing screen, the bar
  /// moving within [start, start + span] of [stage]. Within one try the
  /// percent never goes back. When the phone renders the file again another
  /// way ([onAttempt], from the second try) the line says which try it is
  /// and its percent starts again at 0, while the bar goes on from where it
  /// stood through the rest of this render's share. A late callback after
  /// [close] changes nothing.
  ({
    void Function(double fraction) onProgress,
    void Function(int attempt, int maxAttempts) onAttempt,
    void Function() close,
  }) _renderProgress(
    String base, {
    required PublishFlowStage stage,
    required double start,
    required double span,
    required _PublishProgressReport report,
    ({int current, int total})? step,
    bool longClip = false,
  }) {
    var open = true;
    var shown = -1;
    // The current try's part of the bar, and the furthest value shown.
    var tryStart = start;
    var trySpan = span;
    var reached = start;
    ({int current, int total})? attempt;
    void show(int? percent) {
      final text = _preparationProgressMessage(base,
          percent: percent, step: step, attempt: attempt, longClip: longClip);
      _updatePublishFilesState(() => _successMessage = text);
      final value = tryStart + trySpan * (percent ?? 0) / 100;
      if (value > reached) reached = value;
      report(stage, value, detail: text);
    }

    show(null);
    return (
      onProgress: (fraction) {
        if (!open || !fraction.isFinite) return;
        final percent = (fraction.clamp(0.0, 1.0) * 100).floor();
        if (percent <= shown) return;
        shown = percent;
        show(percent);
      },
      onAttempt: (current, total) {
        if (!open || current < 2) return;
        attempt = (current: current, total: total < current ? current : total);
        tryStart = reached;
        trySpan = start + span - reached;
        shown = 0;
        show(0);
      },
      close: () => open = false,
    );
  }

  /// Sends [file] with the injected uploader, or the API client, passing
  /// the byte count and part retries to whichever can report them. A plain
  /// injected uploader counts as sent when it returns.
  Future<void> _sendPublishFile(
    UploadResult upload,
    File file, {
    required bool Function() isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) {
    final injected = widget.uploadVideoFile;
    if (injected == null) {
      return _apiClient.uploadVideoFile(upload, file,
          isCancelled: isCancelled, onProgress: onProgress, onRetry: onRetry);
    }
    if (injected is UploaderVideoProgressUploader) {
      return injected(upload, file, onProgress: onProgress, onRetry: onRetry);
    }
    return injected(upload, file);
  }

  /// [file]'s size for the upload bar, else [knownBytes].
  int _publishUploadBytes(File file, int? knownBytes) {
    try {
      return file.lengthSync();
    } catch (_) {
      return knownBytes ?? 0;
    }
  }

  /// The upload bar for video files of [fileBytes], reported as upload
  /// updates through [report].
  PublishUploadMeter _publishUploadMeter(
          _PublishProgressReport report, List<int> fileBytes) =>
      PublishUploadMeter(
        fileBytes: fileBytes,
        report: (stage, fraction, detail) =>
            report(stage, fraction, detail: detail, followsBytes: true),
      );

  /// Measures [source], plans with [planned] (TikTok's main is prepared when
  /// [prepareTikTok]), prepares main, then the own copy of every destination
  /// in [sent] that cannot take main, all from [source], so a watermark or a
  /// trimmed part carries into every file. Without TikTok, main is [source]
  /// untouched; when [source] is the seller's original ([sourceIsOriginal])
  /// it is only rewritten as an MP4 with its index at the front (a stream
  /// copy); when that fails a MOV is encoded as an MP4 instead, and only if
  /// that fails too is the original sent as it is. A main that is a new
  /// encode is measured, and a destination it does not suit gets its own
  /// copy instead. A main the API would refuse (WebM, Matroska) stops with
  /// a message to choose an MP4 or MOV. [check] sees each destination of
  /// [sent] with the metadata of the file it will receive. Every prepared
  /// result is added to [temporaries] as soon as it exists, so the caller's
  /// cleanup removes it, and one made without the HDR-to-SDR colour
  /// conversion is noted for the done view. Nothing is uploaded. The caller
  /// counts this source as one render in [budget]; once its files are
  /// planned, that count becomes the renders it really makes, each taking
  /// its slice of the bar.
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
    required PublishRenderBudget budget,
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
      // Nothing is rendered for this source.
      budget.adjust(-1);
      return files..mainUnsupported = true;
    }
    // Which file each destination of [planned] receives, and how each own
    // copy is made. A main file measured below may move a destination it
    // does not suit onto a copy.
    final variants = <SocialPlatform, PublishVideoVariant>{
      ...?plan?.platformVariants
    };
    final specs = <PublishVideoVariant, PublishVideoEncodeSpec>{
      for (final variant
          in plan?.extraVariants ?? const <PublishVideoVariant>[])
        variant: plan!.specFor(variant)!,
    };
    PublishVideoVariant fileFor(SocialPlatform platform) =>
        variants[platform] ?? PublishVideoVariant.main;
    List<SocialPlatform> sentWith(PublishVideoVariant variant) => [
          for (final platform in SocialPlatform.values)
            if (sent.contains(platform) && fileFor(platform) == variant)
              platform
        ];
    // Copies for destinations of [planned] outside [sent] (sent earlier)
    // are not made again.
    List<PublishVideoVariant> copiesToMake() => [
          for (final variant in const [
            PublishVideoVariant.compact,
            PublishVideoVariant.portrait,
          ])
            if (specs.containsKey(variant) && sentWith(variant).isNotEmpty)
              variant
        ];

    final prepare =
        widget.prepareTikTokVideo ?? FfmpegTikTokVideoPreparer().call;
    final longClip =
        (sourceMedia?.durationSeconds ?? 0) > _longPreparationClipSeconds;
    final mainProgress = videoSource?.isHdr == true
        ? _hdrMainPreparationProgress
        : _mainPreparationProgress;
    final rewritesOriginal = !prepareTikTok &&
        sourceIsOriginal &&
        (widget.prepareTikTokVideo != null ||
            Platform.isAndroid ||
            Platform.isIOS);
    // Which file of this source is being made, when it makes more than one:
    // each file's render starts at 0%, so the line says it is a new file.
    var step = 0;
    int renderTotal() =>
        (prepareTikTok || rewritesOriginal ? 1 : 0) + copiesToMake().length;
    ({int current, int total}) nextStep() =>
        (current: ++step, total: renderTotal());
    // The renders of this source counted in [budget] so far: the caller's
    // one until they are planned, then the planned count, which a main
    // file that does not suit a destination can raise below.
    var announced = 1;
    void announceRenders() {
      final total = renderTotal();
      budget.adjust(total - announced);
      announced = total;
    }

    // One render's line and its slice of the bar.
    ({
      void Function(double fraction) onProgress,
      void Function(int attempt, int maxAttempts) onAttempt,
      void Function() close,
    }) renderProgress(String base) {
      final slice = budget.next();
      return _renderProgress(base,
          stage: PublishFlowStage.preparing,
          start: slice.start,
          span: slice.span,
          report: report,
          step: nextStep(),
          longClip: longClip);
    }

    announceRenders();
    if (prepareTikTok) {
      ensureOwned();
      final progress = renderProgress(mainProgress);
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
          onAttempt: progress.onAttempt,
        ));
      } finally {
        progress.close();
      }
      temporaries.add(prepared);
      _noteHdrToneMapSkipped(prepared.hdrToneMapSkipped);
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
    } else if (rewritesOriginal) {
      // The original may be a MOV or keep its index at the end. Only the
      // phone engine can copy it; elsewhere it would return the original.
      ensureOwned();
      final progress = renderProgress(mainProgress);
      final TikTokPreparedVideoResult remuxed;
      try {
        remuxed = await prepare(TikTokVideoPreparationRequest(
          inputFile: source,
          fileName: sourceName,
          isCancelled: isCancelled,
          remuxOnly: true,
          // When Instagram takes main, a MOV the stream copy cannot rewrite
          // is encoded within Instagram's limits, so it needs no own copy.
          spec: sentWith(PublishVideoVariant.main)
                  .contains(SocialPlatform.instagramReels)
              ? _instagramRemuxLimits
              : null,
          onProgress: progress.onProgress,
          onAttempt: progress.onAttempt,
        ));
      } finally {
        progress.close();
      }
      temporaries.add(remuxed);
      _noteHdrToneMapSkipped(remuxed.hdrToneMapSkipped);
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
      // A MOV the stream copy could not rewrite is encoded as MP4 instead:
      // a new file, not the source's streams.
      files
        ..mainReencoded = !remuxed.isPassthrough
        ..mainMeasured = remuxed.measuredMedia;
    }
    if (!_publishUploadVideoTypes.contains(files.mainContentType)) {
      // The upload would be refused with the server's own English line.
      throw const ApiException(_publishVideoFormatUnsupportedMessage,
          statusCode: 400, code: _publishVideoFormatUnsupportedCode);
    }

    // Each destination is checked against the exact file it will receive:
    // the source's reading while main holds the source's own streams, else
    // the measured main file.
    final tikTok = files.tikTok;
    if (tikTok != null && !tikTok.isPassthrough) {
      files
        ..mainReencoded = true
        ..mainMeasured = tikTok.measuredMedia;
    }
    if (!files.mainReencoded) {
      // A stream copy or the original itself: the engine's reading of that
      // file when it has one, else the source's, which has the same streams.
      files.mainMedia = files.mainMeasured ?? sourceMedia;
    } else if (sentWith(PublishVideoVariant.main).any(_hasPublishMediaRules)) {
      // The engine's own reading of the file it made, else a fresh probe.
      files.mainMedia = files.mainMeasured ?? await measure(files.mainFile);
      ensureOwned();
      // A destination the re-encoded main does not suit gets the own copy
      // that destination would get from a source like main, made from
      // [source], instead of an unchecked or refused file.
      final mainMedia = files.mainMedia!;
      final unsuited = {
        for (final platform in sentWith(PublishVideoVariant.main))
          if (_hasPublishMediaRules(platform) &&
              !_publishFileServes(platform, mainMedia))
            platform
      };
      final mainAsSource = unsuited.isEmpty
          ? null
          : PublishVideoSource.fromMediaMetadata(mainMedia);
      if (mainAsSource != null) {
        final fallback = planPublishVideos(
            source: mainAsSource,
            platforms: unsuited,
            mainMustBePrepared: false);
        for (final platform in unsuited) {
          final variant =
              fallback.platformVariants[platform] ?? PublishVideoVariant.main;
          final spec = specs[variant] ?? fallback.specFor(variant);
          if (variant == PublishVideoVariant.main || spec == null) continue;
          specs[variant] = spec;
          variants[platform] = variant;
        }
      }
    }
    for (final platform in sentWith(PublishVideoVariant.main)) {
      accept(platform, files.mainMedia);
    }

    // A destination moved onto its own copy above adds a render.
    announceRenders();
    for (final variant in copiesToMake()) {
      final platforms = sentWith(variant);
      ensureOwned();
      final progress = renderProgress(
          _platformVideoProgressMessage('เตรียม', platforms));
      final TikTokPreparedVideoResult prepared;
      try {
        prepared = await prepare(TikTokVideoPreparationRequest(
          inputFile: source,
          fileName: sourceName,
          isCancelled: isCancelled,
          spec: specs[variant],
          allowPassthrough: false,
          onProgress: progress.onProgress,
          onAttempt: progress.onAttempt,
        ));
      } finally {
        progress.close();
      }
      temporaries.add(prepared);
      _noteHdrToneMapSkipped(prepared.hdrToneMapSkipped);
      ensureOwned();
      final media = prepared.measuredMedia ?? await measure(prepared.file);
      ensureOwned();
      for (final platform in platforms) {
        accept(platform, media);
      }
      files.copies.add(_PublishCopy(platforms, prepared, media));
    }
    return files;
  }

  /// Uploads every copy in [copies] after its main file, each moving
  /// [meter] by its bytes. Returns each destination's copy key and each
  /// key's metadata. A copy's temporary files go once it is uploaded;
  /// [temporaries] keeps any that could not.
  Future<
      ({
        Map<String, String> keys,
        Map<String, PublishMediaMetadata> metadata,
      })> _uploadPublishCopies(
    List<_PublishCopy> copies, {
    required Future<UploadResult> Function(CreateUploadRequest request)
        createUpload,
    required _PublishFileUpload uploadFile,
    required List<TikTokPreparedVideoResult> temporaries,
    required void Function() ensureOwned,
    required PublishUploadMeter meter,
  }) async {
    final keys = <String, String>{};
    final metadata = <String, PublishMediaMetadata>{};
    for (var index = 0; index < copies.length; index++) {
      final copy = copies[index];
      ensureOwned();
      _updatePublishFilesState(() => _successMessage =
          _platformVideoProgressMessage('อัปโหลด', copy.platforms));
      final video = copy.video;
      meter.beginFile(_publishUploadBytes(video.file, video.sizeBytes));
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
        uploadFile: (upload, file) => uploadFile(upload, file,
            onProgress: meter.progress, onRetry: meter.retryPart),
        onRetry: () {
          meter.restartFile();
          _updatePublishFilesState(
              () => _successMessage = publishUploadLinkExpiredNote);
        },
      );
      meter.endFile();
      ensureOwned();
      for (final platform in copy.platforms) {
        keys[platform.apiValue] = upload.videoS3Key;
      }
      metadata[upload.videoS3Key] = copy.media;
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
