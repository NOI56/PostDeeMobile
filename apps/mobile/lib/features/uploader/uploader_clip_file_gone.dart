part of 'uploader_screen.dart';

/// The composer clip's file time and size as last read, for
/// [_UploaderClipFileGone._captionClipStat].
typedef _CaptionClipSeen = ({String path, DateTime modified, int size});

/// A composer whose clip file vanished (2026-12-12).
///
/// Android empties an app's cache folder when the phone runs low on storage
/// (on one test phone about once a minute). Builds before 2026-12-12 kept
/// every picked clip there, and an edited clip still lives there. When the
/// clip vanished while AI was writing, the server had already charged for a
/// caption that never showed, or whose "use this caption" did nothing,
/// because an answer is matched to the clip by its file.
extension _UploaderClipFileGone on _UploaderScreenState {
  /// The time and size of the clip file at [path], for matching an AI
  /// caption answer to the clip it was made for; null when no clip is there.
  ///
  /// A clip that vanished since it was last read keeps the time and size read
  /// then, so an answer already paid for still shows and can be applied. A
  /// file that changed, or another path, does not match.
  ({DateTime modified, int size})? _captionClipStat(String path) {
    if (path.isEmpty) return null;
    final FileStat stat;
    try {
      stat = File(path).statSync();
    } catch (_) {
      return null;
    }
    if (stat.type == FileSystemEntityType.file && stat.size >= 1) {
      _captionClipSeen = (path: path, modified: stat.modified, size: stat.size);
      return (modified: stat.modified, size: stat.size);
    }
    final seen = _captionClipSeen;
    if (stat.type != FileSystemEntityType.notFound ||
        seen == null ||
        seen.path != path) {
      return null;
    }
    return (modified: seen.modified, size: seen.size);
  }

  /// The composer's clip path, read for the AI caption the seller just asked
  /// for while its file is still there (see [_captionClipStat]).
  String _rememberCaptionClip() {
    final path = _localFilePathController.text;
    _captionClipStat(path);
    return path;
  }

  /// Whether [file] still holds a clip.
  bool _clipFileUsable(File file) {
    try {
      return file.existsSync() && file.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Keeps [generated], an answer AI wrote, as the latest one. Its arrival
  /// also ends the note of an earlier answer AI could not write, whether or
  /// not the seller uses this one.
  void _keepCaptionAnswer(_GeneratedCaptionResult generated) {
    _latestGeneratedCaption = generated;
    _aiCaptionFallbackMessage = null;
  }
}
