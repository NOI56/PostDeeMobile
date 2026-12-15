part of 'uploader_screen.dart';

/// The landscape clip's "whole picture / fill the screen" choice on the
/// clip step (owner request 2026-12-10; a small switch beside the clip card
/// since 2026-12-11, [PictureFitSwitch]). A newly picked clip starts with
/// the whole picture; the choice is kept with the draft and used when the
/// files are made ([PublishPictureFit]). A clip that is not landscape always
/// keeps its whole picture, so the choice is neither shown nor sent for it.
///
/// A portrait clip gets the same choice when its frame holds a wide picture
/// between black bars baked into it (owner request 2026-12-15): the picture
/// is found when the clip is picked ([readPictureContent]), and "fill" cuts
/// the middle of that picture.
extension _UploaderPictureFit on _UploaderScreenState {
  bool get _clipIsLandscape {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    return width != null && height != null && width > height;
  }

  /// The wide picture between black bars in this clip's portrait frame, once
  /// read ([widePictureInBars]); null otherwise.
  PictureContentBox? get _clipPictureContent {
    final read = _pictureContentRead;
    final shape = _clipPictureAspectRatio;
    if (read == null ||
        shape == null ||
        read.path != _localFilePathController.text.trim()) {
      return null;
    }
    return widePictureInBars(read.box, frameShape: shape);
  }

  /// The clip has a picture the screen can be filled from.
  bool get _clipCanFill => _clipIsLandscape || _clipPictureContent != null;

  /// This clip's picture has not been read yet: a saved "fill" is kept
  /// until it is (sending reads it again).
  bool get _pictureContentUnread =>
      _pictureContentRead?.path != _localFilePathController.text.trim();

  /// The choice the post is saved and sent with.
  PublishPictureFit get _pictureFitForPost =>
      _clipCanFill || _pictureContentUnread
          ? _pictureFit
          : PublishPictureFit.whole;

  /// The clip card fills its 9:16 box instead of showing the whole frame.
  bool get _previewFillsScreen =>
      _pictureFitForPost == PublishPictureFit.fill;

  /// With [_previewFillsScreen], the picture between bars that fills it.
  PictureContentBox? get _previewFillContent =>
      _previewFillsScreen ? _clipPictureContent : null;

  /// What the clip card fills from: the picture in the chosen cover when
  /// there is one ([_chosenCoverFillContent]), else in the clip's frame.
  PictureContentBox? get _clipCardFillContent =>
      _coverResult == null ? _previewFillContent : _chosenCoverFillContent;

  /// With [_previewFillContent] and a cover chosen from the clip, where that
  /// picture sits in the cover ([pictureContentInCover]): the cover is shown
  /// cut from it, as the send uploads it ([_UploaderCoverUpload]).
  PictureContentBox? get _chosenCoverFillContent {
    final content = _previewFillContent;
    final shape = _clipPictureAspectRatio;
    if (content == null ||
        shape == null ||
        _coverResult?.sourceKind != CoverSourceKind.videoFrame) {
      return null;
    }
    return pictureContentInCover(content, frameShape: shape);
  }

  /// The reader of a clip's picture between black bars: the injected one,
  /// else FFmpeg on the phone, else none.
  PictureContentReader? get _pictureContentReader =>
      widget.readPictureContent ??
      (Platform.isAndroid || Platform.isIOS ? readPictureContent : null);

  /// Reads the picture of the clip at [path] when the clip is picked or
  /// opened, so a portrait frame with a wide picture between black bars
  /// gets the switch. A landscape clip already has it.
  Future<void> _readClipPictureContent(String path) async {
    final reader = _pictureContentReader;
    if (reader == null || path.isEmpty || _clipIsLandscape) return;
    final box = await reader(path, durationSeconds: _videoDurationSeconds);
    if (!mounted || _localFilePathController.text.trim() != path) return;
    setState(() => _pictureContentRead = (path: path, box: box));
  }

  /// The picture "fill" cuts when [fit] fills a frame that is not
  /// landscape (the file sent, read as [video]), from [file]: the clip, or
  /// the whole clip a cut part comes from, so every part of one clip is cut
  /// alike. The clip step's own reading of this clip is used when it found
  /// a picture, so a failed read at send time never quietly drops the fill
  /// the seller saw; otherwise the file is read. Null otherwise.
  Future<PictureContentBox?> _pictureContentToFill(
      File file, PublishVideoSource video, PublishPictureFit fit) async {
    final reader = _pictureContentReader;
    if (fit != PublishPictureFit.fill || video.isLandscape || reader == null) {
      return null;
    }
    final read = _pictureContentRead;
    final isClip = file.path == _localFilePathController.text.trim();
    if (isClip && read != null && read.path == file.path && read.box != null) {
      return read.box;
    }
    return reader(file.path,
        durationSeconds:
            isClip ? _videoDurationSeconds ?? video.durationSeconds : null);
  }

  void _choosePictureFit(PublishPictureFit fit) {
    if (_formBusy || fit == _pictureFit) return;
    setState(() => _pictureFit = fit);
  }

  /// The clip's upright shape in square pixels, as the clip card and the
  /// posted files use it. A full-screen preview plays with it: the player
  /// reports a clip with non-square pixels in its stored shape, which would
  /// squeeze it (a 400:81 clip stored 1080 x 2400 shows as 2400 x 1080).
  double? get _clipPictureAspectRatio {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    if (width == null || height == null) return null;
    return width / height;
  }

  /// Shows [poster], the clip's full-frame still, on the clip card, and makes
  /// the clip's read size agree with the still's shape when they differ
  /// ([videoSizeMatchingPicture]). The still is the picture as FFmpeg decodes
  /// it, which is what the seller sees on the card and what the posted files
  /// are made from: a landscape game recording stored as a portrait frame
  /// (720 x 1600) was read as portrait, so it had no switch and the cover
  /// picker squeezed it (owner, 2026-12-14). Called inside setState.
  void _useVideoPoster(CoverEditorResult poster) {
    _videoPoster = poster;
    final pictureWidth = poster.pictureWidth;
    final pictureHeight = poster.pictureHeight;
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    if (pictureWidth == null ||
        pictureHeight == null ||
        width == null ||
        height == null) {
      return;
    }
    final matched = videoSizeMatchingPicture(
      width: width,
      height: height,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
    );
    if (matched == null) return;
    _widthController.text = '${matched.width}';
    _heightController.text = '${matched.height}';
  }

  /// The clip's first frame, whole, for the switch's two small screens: the
  /// still made for the clip card, else the picker's thumbnail. A chosen
  /// cover is never used here, so the seller always sees their own clip.
  ImageProvider? get _pictureFitFrame {
    final poster = _videoPoster;
    final bytes = poster?.imageBytes;
    if (bytes != null && bytes.isNotEmpty) return MemoryImage(bytes);
    final path = poster?.localImagePath ?? _pickedThumbnailForSelectedClip;
    if (path == null) return null;
    final file = File(path);
    return file.existsSync() ? FileImage(file) : null;
  }

  /// The clip card with a landscape clip's switch beside it on the right,
  /// the card staying in the middle. Any other clip, or a clip still being
  /// copied in, gets the card alone.
  Widget _withPictureFitSwitch(Widget card) {
    if (_selectedVideoName == null ||
        _preparingClip != null ||
        !_clipCanFill) {
      return card;
    }
    final content = _clipPictureContent;
    final shape = _clipPictureAspectRatio;
    final control = PictureFitSwitch(
      value: _pictureFit,
      onChanged:
          _formBusy || _clipCaptionComposer != null ? null : _choosePictureFit,
      frame: _pictureFitFrame,
      content: content == null || shape == null
          ? null
          : (box: content, frameAspectRatio: shape),
    );
    return LayoutBuilder(builder: (context, constraints) {
      const cardWidth = _pictureFitCardWidth;
      final side = (constraints.maxWidth - cardWidth) / 2;
      final gap = (side - PictureFitSwitch.width).clamp(4.0, 14.0);
      final room = side - gap;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          card,
          Positioned(
            top: 0,
            bottom: 0,
            left: constraints.maxWidth / 2 + cardWidth / 2 + gap,
            width: room.clamp(0.0, PictureFitSwitch.width),
            child: Center(
              // A very narrow screen shrinks the switch rather than covering
              // the card.
              child: room >= PictureFitSwitch.width
                  ? control
                  : FittedBox(fit: BoxFit.scaleDown, child: control),
            ),
          ),
        ],
      );
    });
  }
}

/// The selected clip card's width ([_VideoPreviewCard]).
const double _pictureFitCardWidth = 174;
