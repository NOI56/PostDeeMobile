part of 'uploader_screen.dart';

/// The clip editor on the clip step: "ตัดต่อคลิป", and opening it right after
/// a clip is picked. An edited clip replaces the chosen one exactly like
/// picking a new clip.
extension _UploaderClipEditor on _UploaderScreenState {
  bool get _clipEditorAvailable =>
      widget.enableClipEditor &&
      !widget.clipGroupEditor &&
      _clipCaptionComposer == null;

  /// Opens the editor for a clip that was just picked, when the member is
  /// still on the clip step looking at it.
  Future<void> _openClipEditorAfterPick(String pickedPath) async {
    if (!mounted ||
        !_clipEditorAvailable ||
        _currentStep != 0 ||
        _preparingClip != null ||
        _localFilePathController.text != pickedPath ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    await _openClipEditor();
  }

  Future<void> _openClipEditor() async {
    if (!_clipEditorAvailable ||
        _isOpeningClipEditor ||
        _formBusy ||
        _preparingClip != null) {
      return;
    }
    final path = _localFilePathController.text.trim();
    if (path.isEmpty) return;
    _isOpeningClipEditor = true;
    try {
      if (!await _confirmDiscardRunningCaption() || !mounted) return;
      final session = PostDeeAuthSessionStore.instance.captureSession();
      final duration = _videoDurationSeconds;
      final name = _selectedVideoName ?? _fileNameController.text.trim();
      final open = widget.openClipEditor ?? showClipEditor;
      final pickedThumbnail = _pickedThumbnailForSelectedClip;
      final posterBytes = _videoPoster?.imageBytes;
      final posterPath = _videoPoster?.localImagePath;
      final ImageProvider? poster = pickedThumbnail != null
          ? FileImage(File(pickedThumbnail))
          : posterBytes != null
              ? MemoryImage(posterBytes)
              : posterPath != null
                  ? FileImage(File(posterPath))
                  : null;
      final result = await open(
        context,
        ClipEditorRequest(
          video: PickedVideoFile(
            name: name.isEmpty ? _readFileNameFromPath(path) : name,
            path: path,
            sizeBytes: int.tryParse(_sizeBytesController.text.trim()) ?? 0,
            width: _readPositiveInt(_widthController),
            height: _readPositiveInt(_heightController),
            durationSeconds: duration,
          ),
          durationSeconds: duration,
          pickVideo: _pickClipForEditor,
          readVideoMetadata: widget.readVideoMetadata,
          frameSource: widget.trimFrameSource,
          ownerSession: session,
          poster: poster,
        ),
      );
      if (result == null) return;
      // The member, the clip or the screen changed while the editor was open.
      if (!mounted ||
          !session.isCurrent ||
          _localFilePathController.text.trim() != path) {
        if (result.edited) unawaited(_cleanUpClipEdit(result.cleanup));
        return;
      }
      if (result.edited) {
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
      // The editor's next button moves on, like Next on the clip step.
      if (mounted && _currentStep == 0) await _nextStep();
    } finally {
      _isOpeningClipEditor = false;
    }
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
            ? const AndroidClipPicker().pick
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
