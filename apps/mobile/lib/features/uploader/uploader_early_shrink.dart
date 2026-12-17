part of 'uploader_screen.dart';

/// One main file made smaller: the encode and what was measured in it.
typedef _ShrunkMain = ({
  TikTokPreparedVideoResult video,
  PublishMediaMetadata media,
});

/// Smaller uploads (owner decision 2026-12-12): a main file that would be
/// uploaded with the clip's own streams at a phone camera's rate (a stream
/// copy of the clip, TikTok's untouched file, or a fast cut) is encoded
/// again at the recommended upload rate ([publishShrinkSpec]), so the
/// upload is about half as big. The destinations encode every upload again
/// anyway, and at 8-12 Mbps the extra encode is hard to see.
///
/// It runs only ahead of a send, after [_UploaderEarlyRender] has made the
/// send's usual files, and only while nothing else is busy (the AI caption
/// goes first). A send never waits for it: Post uses the smaller files when
/// they are ready, and otherwise uploads the usual files at once while the
/// unfinished encode stops and is deleted. Each smaller file is used only
/// when it is clearly smaller, lasts as long as the file it replaces, and
/// every destination that takes it accepts it (Instagram's video rate,
/// Facebook's 9:16 and 1080p class, TikTok's rules and length limit);
/// otherwise that file goes out as before.
extension _UploaderEarlyShrink on _UploaderScreenState {
  /// Whether a send would upload a main file of [source] with its own
  /// streams at a rate worth shrinking, for the destinations of [sent] that
  /// [files] gives main.
  bool _earlyShrinkWanted(PublishVideoSource source, PublishVideoPlan files,
      Set<SocialPlatform> sent) {
    final main = {
      for (final platform in sent)
        if ((files.platformVariants[platform] ?? PublishVideoVariant.main) ==
            PublishVideoVariant.main)
          platform
    };
    return publishShrinkSpec(source,
            forInstagram: _takesInstagramLimits(main)) !=
        null;
  }

  /// Instagram's file goes to Threads and an Instagram personal account too,
  /// so any of them keeps its limits.
  bool _takesInstagramLimits(Set<SocialPlatform> platforms) =>
      platforms.any((platform) => platform.brand == SocialPlatform.instagramReels) ||
      platforms.contains(SocialPlatform.threads);

  /// The destinations of [sent] that receive main: those without their own
  /// copy.
  Set<SocialPlatform> _earlyMainPlatforms(
          Set<SocialPlatform> sent, List<_PublishCopy> copies) =>
      {
        for (final platform in sent)
          if (!copies.any((copy) => copy.platforms.contains(platform)))
            platform
      };

  /// Makes [kept]'s large main files smaller. Returns [kept] with each
  /// smaller file in place of the one it replaces, published on [work] as
  /// [_EarlyPublishRender.shrunk] (the replaced files are deleted then), or
  /// null when nothing was made smaller or the work stopped; its own files
  /// are deleted then. Never throws.
  Future<_KeptPublishPreparation?> _shrinkEarlyRender(_EarlyPublishRender work,
      _KeptPublishPreparation kept, bool Function() stopped) async {
    final made = <TikTokPreparedVideoResult>[];
    _KeptPublishPreparation? next;
    final replacedPaths = <String>{};
    try {
      _PublishFiles? wholeClip;
      List<_TrimPreparedFile>? trimFiles;
      var tikTok = kept.tikTok;
      final whole = kept.wholeClip;
      if (whole != null && !whole.mainReencoded) {
        final shrunk = await _shrinkEarlyMain(
          file: whole.mainFile,
          fileName: whole.mainFileName,
          media: whole.mainMedia,
          platforms: _earlyMainPlatforms(work.plan.sent, whole.copies),
          tikTokRules: whole.tikTok != null,
          tikTokMaxDurationSeconds: work.inputs.tikTokMaxDurationSeconds,
          stopped: stopped,
          made: made,
        );
        if (shrunk != null) {
          final video = shrunk.video;
          replacedPaths.add(whole.mainFile.path);
          wholeClip = _PublishFiles(
            mainFile: video.file,
            mainFileName: video.fileName,
            mainContentType: video.contentType,
          )
            ..mainSizeBytes = shrunk.media.sizeBytes
            ..mainWidth = shrunk.media.width
            ..mainHeight = shrunk.media.height
            ..tikTok = whole.tikTok == null ? null : video
            ..mainMedia = shrunk.media
            ..mainReencoded = true
            ..mainMeasured = video.measuredMedia
            ..pictureContent = whole.pictureContent;
          wholeClip.copies.addAll(whole.copies);
        }
      }
      final parts = kept.trimFiles;
      if (parts != null) {
        var smaller = false;
        final files = <_TrimPreparedFile>[];
        for (final part in parts) {
          final tikTokRules = part.preparationPolicy != null;
          final shrunk = part.reencoded
              ? null
              : await _shrinkEarlyMain(
                  file: part.file,
                  fileName: part.fileName,
                  media: part.metadata,
                  platforms:
                      _earlyMainPlatforms(part.need.platforms, part.copies),
                  tikTokRules: tikTokRules,
                  tikTokMaxDurationSeconds:
                      work.inputs.tikTokMaxDurationSeconds,
                  stopped: stopped,
                  made: made,
                );
          if (shrunk == null) {
            files.add(part);
            continue;
          }
          smaller = true;
          final video = shrunk.video;
          replacedPaths.add(part.file.path);
          files.add(_TrimPreparedFile(part.need,
              file: video.file, fileName: video.fileName)
            ..width = shrunk.media.width
            ..height = shrunk.media.height
            ..preparationPolicy =
                tikTokRules ? video.videoPreparationPolicy : null
            ..durationSeconds = tikTokRules
                ? video.durationSeconds
                : shrunk.media.durationSeconds
            ..sizeBytes = shrunk.media.sizeBytes
            ..contentType = video.contentType
            ..reencoded = true
            ..metadata = shrunk.media
            ..copies = part.copies
            ..pictureContent = part.pictureContent);
          if (tikTokRules) tikTok = (seconds: video.durationSeconds);
        }
        if (smaller) trimFiles = files;
      }
      if (wholeClip != null || trimFiles != null) {
        next = _KeptPublishPreparation.of(
          key: kept.key,
          prepared: [
            for (final video in kept.prepared)
              if (!replacedPaths.contains(video.file.path)) video,
            ...made,
          ],
          segments: kept.segments,
          wholeClip: wholeClip,
          trimFiles: trimFiles,
          tikTok: tikTok,
        );
      }
    } catch (_) {
      next = null;
    }
    if (next == null || stopped()) {
      for (final video in made) {
        try {
          await video.cleanupTemporaryFiles();
        } catch (_) {/* Temporary files; best effort. */}
      }
      return null;
    }
    // Published in the same step as the check above: a send that takes the
    // work from here on uses these files.
    work.shrunk = next;
    // The larger files they replace are no longer used (a passthrough deletes
    // nothing; a cut goes with the other cuts).
    for (final video in kept.prepared) {
      if (!replacedPaths.contains(video.file.path)) continue;
      try {
        await video.cleanupTemporaryFiles();
      } catch (_) {/* Temporary files; best effort. */}
    }
    return next;
  }

  /// [file] made smaller for [platforms], under TikTok's rules and length
  /// limit when [tikTokRules], or null when it is not worth it or the result
  /// does not serve; a result not used is deleted at once. Every result is
  /// added to [made] while it is kept.
  Future<_ShrunkMain?> _shrinkEarlyMain({
    required File file,
    required String fileName,
    required PublishMediaMetadata? media,
    required Set<SocialPlatform> platforms,
    required bool tikTokRules,
    required int tikTokMaxDurationSeconds,
    required bool Function() stopped,
    required List<TikTokPreparedVideoResult> made,
  }) async {
    final probe =
        widget.probePublishMedia ?? const FfmpegPublishMediaProbe().call;
    Future<PublishMediaMetadata?> read(File file) async {
      try {
        return await probe(file);
      } catch (_) {
        return null;
      }
    }

    final before = media ?? await read(file);
    if (before == null || stopped()) return null;
    final source = PublishVideoSource.fromMediaMetadata(before);
    final spec = source == null
        ? null
        : publishShrinkSpec(source,
            forInstagram: _takesInstagramLimits(platforms));
    final beforeDuration = before.durationSeconds;
    if (spec == null || beforeDuration == null) return null;
    final int beforeBytes;
    try {
      beforeBytes = file.lengthSync();
    } catch (_) {
      return null;
    }
    final prepare =
        widget.prepareTikTokVideo ?? FfmpegTikTokVideoPreparer().call;
    final video = await prepare(TikTokVideoPreparationRequest(
      inputFile: file,
      fileName: fileName,
      isCancelled: stopped,
      maxDurationSeconds: tikTokRules ? tikTokMaxDurationSeconds : null,
      spec: spec,
      allowPassthrough: false,
    ));
    made.add(video);
    final measured = video.isPassthrough || stopped()
        ? null
        : video.measuredMedia ?? await read(video.file);
    final duration = measured?.durationSeconds;
    final bytes = measured?.sizeBytes;
    // Measured, clearly smaller, as long as the file it replaces (within a
    // second), under TikTok's preparation when TikTok's rules apply, and
    // accepted by every destination that takes it.
    if (measured != null &&
        duration != null &&
        bytes != null &&
        bytes > 0 &&
        (measured.width ?? 0) > 0 &&
        (measured.height ?? 0) > 0 &&
        !stopped() &&
        (!tikTokRules ||
            video.videoPreparationPolicy == tikTokVideoPreparationPolicy) &&
        bytes * 100 <= beforeBytes * publishShrinkMaximumSizePercent &&
        (duration - beforeDuration).abs() <= 1.0 &&
        platforms.every((platform) => _publishFileServes(platform, measured))) {
      return (video: video, media: measured);
    }
    made.remove(video);
    try {
      await video.cleanupTemporaryFiles();
    } catch (_) {/* Temporary files; best effort. */}
    return null;
  }
}
