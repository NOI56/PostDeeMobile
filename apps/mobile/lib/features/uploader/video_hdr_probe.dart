import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_session.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';

import 'publish_video_plan.dart';

/// True when [file] holds HDR (PQ or HLG) video. Must never throw: any
/// failure answers false so callers keep their normal SDR path.
typedef VideoHdrProbe = Future<bool> Function(File file);

/// How long [probeVideoIsHdr] waits for FFprobe. It reads only the stream
/// header, so a healthy file answers well within this.
const videoHdrProbeTimeout = Duration(seconds: 5);

/// Reads the FFprobe JSON written by [probeVideoIsHdr]: true when the first
/// video stream's `color_transfer` is PQ or HLG. Anything else, including a
/// missing or malformed answer, is treated as SDR.
bool videoIsHdrFromProbe(Object? decoded) {
  if (decoded is! Map) return false;
  final streams = decoded['streams'];
  if (streams is! List || streams.isEmpty) return false;
  final stream = streams.first;
  if (stream is! Map) return false;
  final colorTransfer = stream['color_transfer'];
  return colorTransfer is String && isHdrColorTransfer(colorTransfer);
}

/// Default [VideoHdrProbe]: reads only the first video stream's
/// `color_transfer` (no decoding). False off Android and iOS, on error and
/// on timeout.
Future<bool> probeVideoIsHdr(File file) async {
  int? sessionId;
  try {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    final session = await FFprobeSession.create([
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-show_entries',
      'stream=color_transfer',
      '-print_format',
      'json',
      '-i',
      file.path,
    ]);
    sessionId = session.getSessionId();
    await FFmpegKitConfig.ffprobeExecute(session).timeout(videoHdrProbeTimeout);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) return false;
    final output = await session.getOutput();
    if (output == null || output.length > 65536) return false;
    return videoIsHdrFromProbe(jsonDecode(output));
  } catch (_) {
    final id = sessionId;
    if (id != null) {
      // Best effort: stop a probe that outlived its timeout.
      unawaited(FFmpegKit.cancel(id).catchError((Object _) {}));
    }
    return false;
  }
}
