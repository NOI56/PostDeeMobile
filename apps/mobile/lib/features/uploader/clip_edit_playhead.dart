import 'dart:math' as math;

/// Moves the clip editor's play line smoothly while the clip plays.
///
/// `video_player` reports the position ten times a second, so the strip under
/// the play line stepped a tenth of a second at a time (owner, 2026-12-16:
/// "ยังดูไม่สมูท"). Between two reports the line runs on at playing speed from
/// the last one, a little at most, and never steps back for a report that
/// comes in late; a jump (a seek, the next piece) starts it again from there.
class ClipEditPlayheadGlide {
  /// How far past the last report the line may run when no new one comes.
  static const maxLead = 0.25;

  /// A report this far behind the line, or ahead of it, is a jump.
  static const jump = 0.5;

  double? _reported;
  double _reportedAt = 0;
  double? _shown;

  /// The player says the timeline is at [time] seconds, at clock [now]
  /// seconds. Returns where the line is.
  double report(double time, double now) {
    final shown = _shown;
    _reported = time;
    _reportedAt = now;
    if (shown == null || time < shown - jump || time > shown + jump) {
      _shown = time;
      return time;
    }
    return _shown = math.max(shown, time);
  }

  /// Where the line is at clock [now], no further than [limit] (the end of
  /// the piece playing); null before the first report.
  double? at(double now, {required double limit}) {
    final reported = _reported;
    final shown = _shown;
    if (reported == null || shown == null) return null;
    final ahead = (now - _reportedAt).clamp(0.0, maxLead).toDouble();
    final target = math.min(reported + ahead, limit);
    return _shown = math.max(shown, target);
  }

  /// Where the player is at clock [now] by its last report, with no limit:
  /// the editor moves on to the next piece on the frame its seam is due, not
  /// at the report after it. Null before the first report.
  double? ahead(double now) {
    final reported = _reported;
    if (reported == null) return null;
    return reported + (now - _reportedAt).clamp(0.0, maxLead).toDouble();
  }

  /// Forgets the reports, after a pause or a seek.
  void reset() {
    _reported = null;
    _shown = null;
  }
}
