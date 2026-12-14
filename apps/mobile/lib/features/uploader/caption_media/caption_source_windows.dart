import 'dart:math' as math;

import 'caption_media_limits.dart';

// The start of every part, for the AI caption of a split set (owner decision
// 2026-12-12).
//
// AI captions look at 10 minutes of a clip at most
// ([aiCaptionMaxSourceSeconds]). For a split set made from a longer clip, the
// first 10 minutes would leave the later parts without an opening line, and
// the shared caption would describe only the start. So the AI is shown the
// start of every part instead, [aiCaptionWindowsMaxSeconds] shared out
// evenly: up to [aiCaptionPartWindowMaxSeconds] a part, a part shorter than
// its share shown whole and its leftover time shared among the others. Ten
// parts get 30 s each, twenty parts 15 s, thirty parts 10 s.

/// The most a split set's AI caption looks at from one part.
const aiCaptionPartWindowMaxSeconds = 30.0;

/// The most a split set's AI caption looks at from all its parts together.
/// It stayed 5 minutes when the whole-clip look grew to 10 (2026-12-15): the
/// joined preview cannot be stopped at a size (each part is described by its
/// place on it, so a cut-off file would leave the later parts unseen), and
/// 10 minutes of busy pictures with their sound could pass the AI media
/// limit.
const aiCaptionWindowsMaxSeconds = 300.0;

/// One stretch of the original clip shown to the AI.
class CaptionSourceWindow {
  const CaptionSourceWindow(this.start, this.seconds);

  /// Where it starts in the original clip, in seconds.
  final double start;

  /// How long it is, in seconds.
  final double seconds;

  double get end => start + seconds;
}

/// Stretches of the original clip, joined one after the other into the
/// media the AI is shown. Their times on that media start at 0.
class CaptionSourceWindows {
  CaptionSourceWindows(List<CaptionSourceWindow> windows)
      : windows = List.unmodifiable(windows);

  final List<CaptionSourceWindow> windows;

  double get totalSeconds =>
      windows.fold(0.0, (total, window) => total + window.seconds);

  /// The last second of the original clip any window needs.
  double get lastSourceSecond =>
      windows.map((window) => window.end).reduce(math.max);

  /// Where window [index] starts on the joined media.
  double offsetOf(int index) {
    var offset = 0.0;
    for (var i = 0; i < index; i++) {
      offset += windows[i].seconds;
    }
    return offset;
  }

  /// The second of the original clip shown at [second] of the joined media.
  double sourceSecondAt(double second) {
    var offset = 0.0;
    for (final window in windows) {
      if (second < offset + window.seconds) {
        return window.start + math.max(0.0, second - offset);
      }
      offset += window.seconds;
    }
    return windows.last.end;
  }

  /// Identifies these windows, so media prepared for other windows is never
  /// sent with them.
  String get key => windows
      .map((window) =>
          '${captionWindowTime(window.start)}+${captionWindowTime(window.seconds)}')
      .join(',');
}

/// A time for FFmpeg: seconds with three decimals.
String captionWindowTime(double seconds) => seconds.toStringAsFixed(3);

/// How many seconds each part of [partSeconds] gets: at most [cap] each and
/// [total] together, shared out evenly, a part shorter than its share
/// getting all of itself and the rest going to the others. Shares are cut to
/// whole milliseconds.
List<double> captionPartWindowSeconds(
  List<double> partSeconds, {
  double total = aiCaptionWindowsMaxSeconds,
  double cap = aiCaptionPartWindowMaxSeconds,
}) {
  final shares = List<double>.filled(partSeconds.length, 0);
  final order = [for (var index = 0; index < partSeconds.length; index++) index]
    ..sort((a, b) => partSeconds[a].compareTo(partSeconds[b]));
  var left = total;
  for (var position = 0; position < order.length; position++) {
    final index = order[position];
    final fair = left / (order.length - position);
    final share =
        math.max(0.0, math.min(partSeconds[index], math.min(cap, fair)));
    shares[index] = (share * 1000).floor() / 1000;
    left -= shares[index];
  }
  return shares;
}

/// The windows for a split set's numbered parts, given as their times in the
/// original clip in the order they are numbered. Parts may overlap (channels
/// split differently); each still gets its own window. Null for fewer than
/// two parts or a part without length.
CaptionSourceWindows? captionPartWindows(
    List<({double start, double end})> parts) {
  if (parts.length < 2) return null;
  for (var index = 0; index < parts.length; index++) {
    final part = parts[index];
    if (!part.start.isFinite ||
        !part.end.isFinite ||
        part.start < 0 ||
        part.end <= part.start) {
      return null;
    }
  }
  final shares = captionPartWindowSeconds(
      [for (final part in parts) part.end - part.start]);
  if (shares.any((share) => share <= 0)) return null;
  return CaptionSourceWindows([
    for (var index = 0; index < parts.length; index++)
      CaptionSourceWindow(parts[index].start, shares[index]),
  ]);
}

/// An FFmpeg concat list that plays [windows] of the file at [path] one
/// after the other (read with `-f concat -safe 0 -i <list>`).
String captionWindowsConcatList(String path, CaptionSourceWindows windows) {
  // A quote inside the path closes the quoted text, adds an escaped quote
  // and opens it again.
  final quoted = "'${path.replaceAll("'", r"'\''")}'";
  final buffer = StringBuffer('ffconcat version 1.0\n');
  for (final window in windows.windows) {
    buffer
      ..writeln('file $quoted')
      ..writeln('inpoint ${captionWindowTime(window.start)}')
      ..writeln('outpoint ${captionWindowTime(window.end)}');
  }
  return buffer.toString();
}

/// FFmpeg inputs and filter that join [windows] of the clip at [path]
/// for sound that has to be encoded anyway: one input per window, each
/// read from its exact start, their sound joined as `[sound]`.
List<String> captionWindowsSoundInputs(
        String path, CaptionSourceWindows windows) =>
    [
      for (final window in windows.windows) ...[
        '-ss',
        captionWindowTime(window.start),
        '-t',
        captionWindowTime(window.seconds),
        '-i',
        path,
      ],
      '-filter_complex',
      '${[
        for (var index = 0; index < windows.windows.length; index++)
          '[$index:a:0]'
      ].join()}concat=n=${windows.windows.length}:v=0:a=1[sound]',
      '-map',
      '[sound]',
    ];
