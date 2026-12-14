/// AI captions look at the first 10 minutes of a clip at most (owner
/// decisions: first 3 minutes on 2026-12-12, widened to 5 the same day,
/// widened to 10 on 2026-12-15). A longer clip still gets a caption, written
/// from its first 10 minutes: its sound, its Smart preview and its stills all
/// stop there. Most selling clips show the product, its strengths and its
/// price early; a longer look costs more per caption and, on a slow phone,
/// takes longer to prepare than the caption step allows.
const aiCaptionMaxSourceSeconds = 600;

/// The most bytes the Smart caption preview file may take. The API accepts
/// 15,000,000 bytes of caption media in all, and the uploader keeps 1.5 MB of
/// that for the stills (`aiCaptionWholeClipMaxBytes` in `uploader_screen.dart`,
/// 13,500,000); this stays under it because FFmpeg's `-fs` stop overshoots by
/// the file's index, about 1.5% (6,085,157 bytes for `-fs 6000000`,
/// measured 2026-12-15).
const aiCaptionPreviewMaxBytes = 13200000;

/// The room kept for the Smart preview's pictures per second of look. The
/// preview (mpeg4 `-q:v 5`, 1 frame a second, 480 px short side) took 78-113
/// kbps of picture on five real long clips on desktop FFmpeg (2026-12-15):
/// about 9,750-14,100 bytes a second, so this is the top of that range.
const captionPreviewPictureBytesPerSecond = 14000;

/// The part of a clip of [durationSeconds] that AI captions look at: the
/// whole clip up to [aiCaptionMaxSourceSeconds]. Null stays null.
double? aiCaptionSourceSeconds(double? durationSeconds) =>
    durationSeconds == null || durationSeconds > aiCaptionMaxSourceSeconds
        ? (durationSeconds == null
            ? null
            : aiCaptionMaxSourceSeconds.toDouble())
        : durationSeconds;

/// The time range of a split part that AI captions can see, in seconds of
/// the original clip: null when the part starts at or after
/// [aiCaptionMaxSourceSeconds], otherwise the part with its end cut there,
/// so the AI is never told about time it was not shown.
({double start, double end})? aiCaptionPartRange(
    double startSeconds, double endSeconds) {
  if (startSeconds >= aiCaptionMaxSourceSeconds) return null;
  return (
    start: startSeconds,
    end: endSeconds > aiCaptionMaxSourceSeconds
        ? aiCaptionMaxSourceSeconds.toDouble()
        : endSeconds,
  );
}

/// Whether a clip of [durationSeconds] is longer than AI captions look at.
bool aiCaptionClipIsLonger(double? durationSeconds) =>
    durationSeconds != null && durationSeconds > aiCaptionMaxSourceSeconds;
