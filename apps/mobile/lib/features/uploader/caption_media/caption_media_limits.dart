/// AI captions look at the first 5 minutes of a clip at most (owner decision
/// 2026-12-12: first 3 minutes, widened to 5 the same day). A longer clip
/// still gets a caption, written from its first 5 minutes: its sound, its
/// Smart preview and its stills all stop there. Most selling clips show the
/// product, its strengths and its price early; a longer look costs more per
/// caption and, on a slow phone, takes longer to prepare than the caption
/// step allows.
const aiCaptionMaxSourceSeconds = 300;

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
