import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

// A clip whose frame holds a wider picture with black bars baked in above
// and below it: a landscape clip saved from another app as a portrait video,
// or a landscape game recorded on a phone held upright (owner request
// 2026-12-15, item 3 of the 2026-12-14 clip-shape check). The frame is
// portrait, so the clip step offered no "fill the screen" choice, and fill
// cut the middle of the whole frame, bars included. The picture inside the
// bars is found here with FFmpeg's `cropdetect`; fill then cuts the middle
// of that picture instead.

/// Where a clip's picture sits inside its upright frame, as fractions of the
/// frame's width and height (so it is the same for a picture stored in
/// non-square pixels once they are made square).
class PictureContentBox {
  const PictureContentBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  /// The picture's shape in square pixels, in a frame of that shape.
  double shapeIn(double frameShape) => frameShape * width / height;

  @override
  bool operator ==(Object other) =>
      other is PictureContentBox &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() =>
      'PictureContentBox(left: $left, top: $top, width: $width, height: $height)';
}

/// The side, in pixels, of the square each sampled frame is scaled to
/// before `cropdetect` looks at it: fractions to a quarter of a percent.
const pictureContentProbeSide = 400;

/// A picture this much wider than tall (in square pixels) counts as wide
/// enough to fill the screen from; a nearly square one does not.
const pictureContentMinWideShape = 1.1;

/// The bars must take at least this share of the frame's height together,
/// so a frame with a thin dark edge is not taken for one with bars.
const pictureContentMaxHeightShare = 0.85;

/// The clip times (seconds) whose frames are checked: five spread over the
/// clip, or five in its first ten seconds when its length is unknown (a
/// time past the end gives no frame and is left out). A picture that
/// reaches the bars in any of them (a bright scene, a turned phone) shows
/// there are no bars to cut.
List<double> pictureContentSampleTimes(double? durationSeconds) {
  final duration = durationSeconds;
  if (duration == null || !duration.isFinite || duration <= 0) {
    return const [0, 1, 3, 6, 10];
  }
  return [for (final share in const [.1, .3, .5, .7, .9]) duration * share];
}

/// FFmpeg arguments that check two frames at each of [times] in the clip at
/// [inputPath], each scaled to [pictureContentProbeSide] square, and write
/// what `cropdetect` finds (frame metadata, whatever the log level) to the
/// file at `reportPaths[i]` for `times[i]`.
List<String> pictureContentDetectArguments({
  required String inputPath,
  required List<double> times,
  required List<String> reportPaths,
}) {
  assert(times.length == reportPaths.length);
  return [
    '-v',
    'error',
    for (final time in times) ...[
      '-ss',
      time.toStringAsFixed(3),
      '-i',
      inputPath,
    ],
    for (var index = 0; index < times.length; index++) ...[
      '-map',
      '$index:v:0',
      '-an',
      '-frames:v',
      '2',
      '-vf',
      _detectFilter(reportPaths[index]),
      '-f',
      'null',
      '-',
    ],
  ];
}

String _detectFilter(String reportPath) =>
    'scale=$pictureContentProbeSide:$pictureContentProbeSide,'
    'cropdetect=round=2:reset=0:skip=0,'
    "metadata=mode=print:file='$reportPath'";

final _reportValue = RegExp(r'lavfi\.cropdetect\.(x|y|w|h)=(-?\d+)');

/// The smallest box holding every picture `cropdetect` reported in
/// [reports] (its metadata files), as fractions of the frame. A frame
/// that is black all over reports no picture and is left out. Null when no
/// frame showed a picture.
PictureContentBox? pictureContentFromReports(Iterable<String> reports) {
  const side = pictureContentProbeSide;
  int? left, top, right, bottom;
  for (final report in reports) {
    for (final frame in report.split(RegExp(r'^frame:', multiLine: true))) {
      final values = <String, int>{
        for (final match in _reportValue.allMatches(frame))
          match.group(1)!: int.parse(match.group(2)!),
      };
      final x = values['x'], y = values['y'], w = values['w'], h = values['h'];
      if (x == null || y == null || w == null || h == null) continue;
      if (w <= 0 || h <= 0 || x < 0 || y < 0) continue;
      left = math.min(left ?? x, x);
      top = math.min(top ?? y, y);
      right = math.max(right ?? x + w, x + w);
      bottom = math.max(bottom ?? y + h, y + h);
    }
  }
  if (left == null || top == null || right == null || bottom == null) {
    return null;
  }
  right = math.min(right, side);
  bottom = math.min(bottom, side);
  if (right <= left || bottom <= top) return null;
  return PictureContentBox(
    left: left / side,
    top: top / side,
    width: (right - left) / side,
    height: (bottom - top) / side,
  );
}

/// [box] when it is a wide picture between black bars in a frame that is
/// not wide itself ([frameShape] = width / height in square pixels), else
/// null: only such a clip gets the "fill the screen" choice from its
/// picture. A wide frame keeps the choice it has always had.
PictureContentBox? widePictureInBars(PictureContentBox? box,
    {required double frameShape}) {
  if (box == null || !frameShape.isFinite || frameShape <= 0) return null;
  if (frameShape > 1) return null;
  if (box.height > pictureContentMaxHeightShare) return null;
  if (box.shapeIn(frameShape) < pictureContentMinWideShape) return null;
  return box;
}

/// The cut "fill the screen" makes from a frame whose picture sits in
/// [box]: the middle of that picture, at the shape of [width] x [height],
/// as fractions of the [frameWidth] x [frameHeight] upright frame in square
/// pixels.
({double left, double top, double width, double height}) contentFillCrop(
  PictureContentBox box, {
  required int frameWidth,
  required int frameHeight,
  required int width,
  required int height,
}) {
  final pictureShape = frameWidth * box.width / (frameHeight * box.height);
  final shape = width / height;
  var cutLeft = 0.0, cutTop = 0.0, cutWidth = 1.0, cutHeight = 1.0;
  if (pictureShape > shape) {
    cutWidth = math.min(1.0, shape / pictureShape);
    cutLeft = (1 - cutWidth) / 2;
  } else {
    cutHeight = math.min(1.0, pictureShape / shape);
    cutTop = (1 - cutHeight) / 2;
  }
  return (
    left: box.left + box.width * cutLeft,
    top: box.top + box.height * cutTop,
    width: box.width * cutWidth,
    height: box.height * cutHeight,
  );
}

/// The shape of a cover image (width / height): the 9:16 cut from the
/// middle of the frame that the cover processor makes.
const pictureCoverShape = 9 / 16;

/// [box] (fractions of a frame of [frameShape], width / height in square
/// pixels) as fractions of the 9:16 cover cut from that frame's middle, so a
/// chosen cover can show the picture between the bars the way the uploaded
/// cover is cut from it. A part of the box outside the cover falls outside
/// 0..1.
PictureContentBox pictureContentInCover(PictureContentBox box,
    {required double frameShape}) {
  if (!frameShape.isFinite || frameShape <= 0) return box;
  var cutLeft = 0.0, cutTop = 0.0, cutWidth = 1.0, cutHeight = 1.0;
  if (frameShape > pictureCoverShape) {
    cutWidth = pictureCoverShape / frameShape;
    cutLeft = (1 - cutWidth) / 2;
  } else {
    cutHeight = frameShape / pictureCoverShape;
    cutTop = (1 - cutHeight) / 2;
  }
  return PictureContentBox(
    left: (box.left - cutLeft) / cutWidth,
    top: (box.top - cutTop) / cutHeight,
    width: box.width / cutWidth,
    height: box.height / cutHeight,
  );
}

String _fraction(double value) => value.toStringAsFixed(5);

/// FFmpeg's cut of the picture in [box] out of a square-pixel frame, at
/// even sides and offsets. Put it after `publishSquarePixelsFilter` and
/// before `publishFillCropFilter`, which then cuts the picture's middle.
String pictureContentCropFilter(PictureContentBox box) =>
    "crop=w='max(2,trunc(iw*${_fraction(box.width)}/2)*2)'"
    ":h='max(2,trunc(ih*${_fraction(box.height)}/2)*2)'"
    ":x='trunc(iw*${_fraction(box.left)}/2)*2'"
    ":y='trunc(ih*${_fraction(box.top)}/2)*2'";

/// Finds the picture of the clip at a path, or null when there are no bars
/// or it could not be read.
typedef PictureContentReader = Future<PictureContentBox?> Function(
    String path,
    {double? durationSeconds});

final _readPictureContentCache = <String, Future<PictureContentBox?>>{};

/// [PictureContentReader] with FFmpeg: the picture inside black bars of the
/// clip at [path] ([pictureContentFromReports] over
/// [pictureContentSampleTimes]), or null. The answer is kept for this app
/// run per file (path, size and change time), so the clip step and its
/// send read a clip once. Never throws.
Future<PictureContentBox?> readPictureContent(String path,
    {double? durationSeconds}) async {
  String key;
  try {
    final stat = await File(path).stat();
    key = '$path|${stat.size}|${stat.modified.microsecondsSinceEpoch}';
  } catch (_) {
    return null;
  }
  final cached = _readPictureContentCache[key];
  if (cached != null) return cached;
  final read = _detect(path, durationSeconds);
  _readPictureContentCache[key] = read;
  final box = await read;
  // A failed read may be tried again later.
  if (box == null) unawaited(_readPictureContentCache.remove(key));
  return box;
}

Future<PictureContentBox?> _detect(String path, double? durationSeconds) async {
  Directory? directory;
  try {
    directory = await Directory.systemTemp.createTemp('postdee-bars-');
    final times = pictureContentSampleTimes(durationSeconds);
    final reports = [
      for (var index = 0; index < times.length; index++)
        '${directory.path}${Platform.pathSeparator}frames-$index.txt',
    ];
    final session = await FFmpegKit.executeWithArguments(
        pictureContentDetectArguments(
            inputPath: path, times: times, reportPaths: reports));
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
    final texts = <String>[];
    for (final report in reports) {
      final file = File(report);
      if (await file.exists()) texts.add(await file.readAsString());
    }
    return pictureContentFromReports(texts);
  } catch (_) {
    return null;
  } finally {
    try {
      await directory?.delete(recursive: true);
    } catch (_) {/* The OS empties its temporary folder. */}
  }
}
