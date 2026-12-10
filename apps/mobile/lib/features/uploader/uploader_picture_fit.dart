part of 'uploader_screen.dart';

/// The landscape clip's "whole picture / fill the screen" choice on the
/// clip step (owner request 2026-12-10). A newly picked clip starts with the
/// whole picture; the choice is kept with the draft and used when the files
/// are made ([PublishPictureFit]). A clip that is not landscape always keeps
/// its whole picture, so the choice is neither shown nor sent for it.
extension _UploaderPictureFit on _UploaderScreenState {
  bool get _clipIsLandscape {
    final width = _readPositiveInt(_widthController);
    final height = _readPositiveInt(_heightController);
    return width != null && height != null && width > height;
  }

  /// The choice the post is saved and sent with.
  PublishPictureFit get _pictureFitForPost =>
      _clipIsLandscape ? _pictureFit : PublishPictureFit.whole;

  /// The clip card fills its 9:16 box instead of showing the whole frame.
  bool get _previewFillsScreen =>
      _pictureFitForPost == PublishPictureFit.fill;

  void _choosePictureFit(PublishPictureFit fit) {
    if (_formBusy || fit == _pictureFit) return;
    setState(() => _pictureFit = fit);
  }

  /// The clip's whole frame for the two small screens: the still made for
  /// the clip card, else the picker's thumbnail. A chosen cover is already
  /// cut to 9:16, so it is never used here.
  ImageProvider? get _pictureFitFrame {
    final poster = _videoPoster;
    final bytes = poster?.imageBytes;
    if (bytes != null && bytes.isNotEmpty) return MemoryImage(bytes);
    final path = poster?.localImagePath ?? _pickedThumbnailForSelectedClip;
    if (path == null) return null;
    final file = File(path);
    return file.existsSync() ? FileImage(file) : null;
  }

  Widget _buildPictureFitChoice() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: PictureFitChoice(
          value: _pictureFit,
          onChanged: _formBusy || _clipCaptionComposer != null
              ? null
              : _choosePictureFit,
          frame: _pictureFitFrame,
        ),
      );
}
