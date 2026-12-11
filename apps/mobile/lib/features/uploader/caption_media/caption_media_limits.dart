/// AI captions look at the first 3 minutes of a clip at most (owner decision
/// 2026-12-12). A longer clip still gets a caption, written from its first
/// 3 minutes: its sound, its Smart preview and its stills all stop there.
/// Most selling clips show the product, its strengths and its price early,
/// and a 10-minute clip cost up to about 1.5 times as much per caption and,
/// on a slow phone, took longer to prepare than the caption step allows.
const aiCaptionMaxSourceSeconds = 180;

/// The part of a clip of [durationSeconds] that AI captions look at: the
/// whole clip up to [aiCaptionMaxSourceSeconds]. Null stays null.
double? aiCaptionSourceSeconds(double? durationSeconds) =>
    durationSeconds == null || durationSeconds > aiCaptionMaxSourceSeconds
        ? (durationSeconds == null
            ? null
            : aiCaptionMaxSourceSeconds.toDouble())
        : durationSeconds;

/// Whether a clip of [durationSeconds] is longer than AI captions look at.
bool aiCaptionClipIsLonger(double? durationSeconds) =>
    durationSeconds != null && durationSeconds > aiCaptionMaxSourceSeconds;
