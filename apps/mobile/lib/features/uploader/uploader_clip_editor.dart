part of 'uploader_screen.dart';

/// The clip editor on phones, in place of "เลือกช่วงคลิป" (owner decision
/// 2026-11-30): picking a clip no longer opens it and the clip step has no
/// "ตัดต่อคลิป" button. A plain part is recorded for the channels being
/// trimmed only, like the old trimmer; any other edit replaces the clip on
/// every channel exactly like picking a new clip.
///
/// The scissors on the composer's preview (owner request 2026-12-02) open
/// the editor with no channel limit, for a clip of any length.
extension _UploaderClipEditor on _UploaderScreenState {
  bool get _clipEditorAvailable =>
      widget.enableClipEditor &&
      !widget.clipGroupEditor &&
      _clipCaptionComposer == null;

  /// The editor from the preview's scissors. Any edit, a plain trim
  /// included, makes a new clip for every channel, like picking a new clip;
  /// closing it or keeping the clip as it was changes nothing.
  Future<void> _openClipEditorFromPreview() async {
    final path = _localFilePathController.text.trim();
    if (!_clipEditorAvailable ||
        path.isEmpty ||
        _isOpeningClipEditor ||
        _formBusy ||
        _preparingClip != null) {
      return;
    }
    final source = _videoDurationSeconds;
    _isOpeningClipEditor = true;
    // The editor renders on the same video engine, and an edit replaces the
    // clip, so files made ahead for this clip stop and go.
    _dropEarlyPublishRender();
    try {
      final session = PostDeeAuthSessionStore.instance.captureSession();
      final result = await (widget.openClipEditor ?? showClipEditor)(
        context,
        ClipEditorRequest(
          video: _clipEditorVideo(path),
          durationSeconds: source,
          pickVideo: _pickClipForEditor,
          readVideoMetadata: widget.readVideoMetadata,
          frameSource: widget.trimFrameSource,
          ownerSession: session,
          poster: _clipEditorPoster,
        ),
      );
      if (result == null || !result.edited) return;
      // The member, the clip or the screen changed while the editor was open.
      if (!mounted ||
          !session.isCurrent ||
          _localFilePathController.text.trim() != path) {
        unawaited(_cleanUpClipEdit(result.cleanup));
        return;
      }
      await _useEditedClip(result);
    } finally {
      _isOpeningClipEditor = false;
    }
  }

  /// "Choose the section" for [rules]' channels in the clip editor. Returns
  /// the part for every channel in [rules], or null when the editor was
  /// closed or its edit replaced the clip for every channel instead.
  Future<Map<SocialPlatform, ChannelTrimRange>?> _openClipEditorForSection(
    Map<SocialPlatform, PlatformVideoDurationRule> rules, {
    SocialPlatform? initialPlatform,
  }) async {
    final source = _videoDurationSeconds;
    final path = _localFilePathController.text.trim();
    if (source == null ||
        path.isEmpty ||
        rules.isEmpty ||
        _isOpeningClipEditor ||
        _formBusy ||
        _preparingClip != null) {
      return null;
    }
    final platforms = SocialPlatform.values.where(rules.containsKey).toList();
    // One part goes to every channel here, so it keeps to the strictest
    // limits; a channel's own "Edit part" can still give it another part.
    final maximum = platforms
        .map((platform) => channelTrimMaximumSeconds(rules[platform]!))
        .reduce((a, b) => a < b ? a : b);
    final minimum = platforms
        .map((platform) => channelTrimMinimumSeconds(rules[platform]!))
        .reduce((a, b) => a > b ? a : b);
    final initial = _sectionStart(platforms,
        initialPlatform: initialPlatform,
        source: source,
        minimum: minimum,
        maximum: maximum);
    _isOpeningClipEditor = true;
    try {
      final session = PostDeeAuthSessionStore.instance.captureSession();
      final result = await (widget.openClipEditor ?? showClipEditor)(
        context,
        ClipEditorRequest(
          video: _clipEditorVideo(path),
          durationSeconds: source,
          pickVideo: _pickClipForEditor,
          readVideoMetadata: widget.readVideoMetadata,
          frameSource: widget.trimFrameSource,
          ownerSession: session,
          poster: _clipEditorPoster,
          section: ClipEditorSection(
            channels: [
              for (final platform in platforms)
                platform.localizedLabel(postDeeLanguageCode(context)),
            ],
            initialRange: initial,
            minimumSeconds: minimum,
            maximumSeconds: maximum,
          ),
        ),
      );
      if (result == null) return null;
      // The member, the clip or the screen changed while the editor was open.
      if (!mounted ||
          !session.isCurrent ||
          _localFilePathController.text.trim() != path ||
          _videoDurationSeconds != source) {
        if (result.edited) unawaited(_cleanUpClipEdit(result.cleanup));
        return null;
      }
      if (result.edited) {
        await _useEditedClip(result);
        return null;
      }
      final range = result.section;
      if (range == null) return null;
      // The editor keeps to these limits; check like the old trimmer did.
      for (final platform in platforms) {
        if (validateChannelTrimRange(range,
                sourceDurationSeconds: source, rule: rules[platform]!) !=
            null) {
          return null;
        }
      }
      return {for (final platform in platforms) platform: range};
    } finally {
      _isOpeningClipEditor = false;
    }
  }

  /// The part the editor opens with: a channel's own part when it fits
  /// every channel being trimmed, else the start of the clip.
  ChannelTrimRange _sectionStart(
    List<SocialPlatform> platforms, {
    required SocialPlatform? initialPlatform,
    required double source,
    required double minimum,
    required double maximum,
  }) {
    for (final platform in [
      if (initialPlatform != null) initialPlatform,
      ...platforms,
    ]) {
      final range = _channelTrimRangeFor(platform);
      if (range != null &&
          range.endSeconds <= source &&
          range.durationSeconds <= maximum &&
          range.durationSeconds >= minimum) {
        return range;
      }
    }
    return ChannelTrimRange.snapped(
        startSeconds: 0, endSeconds: source < maximum ? source : maximum);
  }

  /// The split screen for the clip at [path]. Its "ปรับ" opens the clip
  /// editor on one part (owner request 2026-12-04).
  ClipSplitScreen _clipSplitScreen(
      String path, double duration, AuthSessionBinding session) {
    final video = _clipEditorVideo(path);
    return ClipSplitScreen(
      sourceDurationSeconds: duration,
      videoName: _selectedVideoName ?? _readFileNameFromPath(path),
      videoFile: File(path),
      videoWidth: video.width,
      videoHeight: video.height,
      ownerSession: session,
      initialPlatforms: _clipSplitPlatforms,
      tikTokDirectPost:
          _platformSettings.tiktokPublishMode == TikTokPublishMode.directPost,
      tikTokMaxDurationSeconds: _tikTokGuideMaximum,
      freeReminders: reminderPostsFreeOnPlan(_postQuota?.plan),
      frameSource: widget.trimFrameSource,
      readVideoMetadata: widget.readVideoMetadata,
      openClipEditor: widget.openClipEditor,
    );
  }

  PickedVideoFile _clipEditorVideo(String path) {
    final name = _selectedVideoName ?? _fileNameController.text.trim();
    return PickedVideoFile(
      name: name.isEmpty ? _readFileNameFromPath(path) : name,
      path: path,
      sizeBytes: int.tryParse(_sizeBytesController.text.trim()) ?? 0,
      width: _readPositiveInt(_widthController),
      height: _readPositiveInt(_heightController),
      durationSeconds: _videoDurationSeconds,
    );
  }

  /// A still the composer already has (the picker's thumbnail or the
  /// clip's poster), so the editor never opens blank.
  ImageProvider? get _clipEditorPoster {
    final pickedThumbnail = _pickedThumbnailForSelectedClip;
    final posterBytes = _videoPoster?.imageBytes;
    final posterPath = _videoPoster?.localImagePath;
    return pickedThumbnail != null
        ? FileImage(File(pickedThumbnail))
        : posterBytes != null
            ? MemoryImage(posterBytes)
            : posterPath != null
                ? FileImage(File(posterPath))
                : null;
  }

  /// Puts the editor's new file in place of the clip, for every channel. A
  /// running AI caption is asked about first, as when picking another clip.
  Future<void> _useEditedClip(ClipEditorResult result) async {
    if (!await _confirmDiscardRunningCaption() || !mounted) {
      unawaited(_cleanUpClipEdit(result.cleanup));
      return;
    }
    final previous = _clipEditCleanup;
    _clipEditCleanup = result.cleanup;
    await _applyPickedVideo(result.video);
    if (!mounted) return;
    if (_localFilePathController.text != result.video.path) {
      // The edited clip could not be used; the earlier one stays.
      _clipEditCleanup = previous;
      unawaited(_cleanUpClipEdit(result.cleanup));
      return;
    }
    unawaited(_cleanUpClipEdit(previous));
  }

  Future<void> _cleanUpClipEdit(Future<void> Function()? cleanup) async {
    if (cleanup == null) return;
    try {
      await cleanup();
    } catch (_) {
      // A leftover folder is removed with old exports later.
    }
  }

  /// Picks a clip to add in the editor, waiting for its copy into the app.
  Future<PickedVideoFile?> _pickClipForEditor() async {
    final clipPicker = widget.pickClip ??
        (widget.pickVideo == null && Platform.isAndroid
            ? () => const AndroidClipPicker().pickWithGallery(context)
            : null);
    if (clipPicker == null) {
      final picker = widget.pickVideo ?? GalleryVideoPicker().pickVideo;
      return picker();
    }
    final pending = await clipPicker();
    if (pending == null) return null;
    try {
      return await pending.ready;
    } on ClipPreparationCancelled {
      return null;
    }
  }
}
