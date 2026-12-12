import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// The folder in the app's own files folder that `MainActivityTest.java`
/// fills with the benchmark clips before the Dart tests start. The clips are
/// pushed to the phone (`/data/local/tmp/postdee-bench`) by
/// `tool/device_benchmark.ps1`, or by hand with `adb push`.
const benchClipFolderName = 'postdee-bench';

/// 60 s, 1080x1920, 30 fps, H.264 High at about 12 Mbps with a keyframe every
/// second and stereo AAC: close to what a phone camera records.
const benchPortraitClipName = 'postdee-bench-portrait-60s.mp4';

/// 30 s, 1920x1080, 30 fps, H.264 at about 10 Mbps with stereo AAC: a
/// landscape clip, which YouTube and Facebook get on a 9:16 canvas.
const benchLandscapeClipName = 'postdee-bench-landscape-30s.mp4';

/// 20 s, 2160x3840, 30 fps, H.264 at about 35 Mbps with a keyframe every
/// second: a 4K phone recording. Optional; pushed only by runs that time 4K.
const benchFourKClipName = 'postdee-bench-4k-20s.mp4';

/// Every result line in the phone log starts with this, so
/// `tool/device_benchmark.ps1` can find it in Test Lab's logcat.
const benchLogTag = 'POSTDEE_BENCH';

class BenchClips {
  const BenchClips({required this.portrait, required this.landscape});
  final File portrait;
  final File landscape;
}

Future<BenchClips> locateBenchClips() async {
  final support = await getApplicationSupportDirectory();
  final folder = '${support.path}${Platform.pathSeparator}$benchClipFolderName';
  final portrait =
      File('$folder${Platform.pathSeparator}$benchPortraitClipName');
  final landscape =
      File('$folder${Platform.pathSeparator}$benchLandscapeClipName');
  for (final clip in [portrait, landscape]) {
    if (!await clip.exists() || await clip.length() == 0) {
      throw StateError('Benchmark clip ${clip.path} is missing. Push the clips '
          'to /data/local/tmp/$benchClipFolderName before the test starts '
          '(see tool/device_benchmark.ps1).');
    }
  }
  return BenchClips(portrait: portrait, landscape: landscape);
}

/// Times each step and writes one JSON line per step to the phone log, plus
/// a summary file in the app's external files folder (readable over adb and
/// pulled by Test Lab).
class BenchRecorder {
  final _entries = <Map<String, Object?>>[];
  Map<String, Object?> device = const {};

  Future<T> time<T>(
    String step,
    Future<T> Function() body, {
    Map<String, Object?> Function(T value)? details,
  }) async {
    final watch = Stopwatch()..start();
    try {
      final value = await body();
      watch.stop();
      record(step, watch.elapsed, ok: true, details: details?.call(value));
      return value;
    } catch (error) {
      watch.stop();
      record(step, watch.elapsed, ok: false, error: '$error');
      rethrow;
    }
  }

  void record(String step, Duration elapsed,
      {required bool ok, Map<String, Object?>? details, String? error}) {
    final entry = <String, Object?>{
      'step': step,
      'ok': ok,
      'seconds':
          double.parse((elapsed.inMilliseconds / 1000).toStringAsFixed(2)),
      // Memory of the whole app process (Dart, native video engines and
      // Java together), in megabytes.
      'rssMb': ProcessInfo.currentRss ~/ (1024 * 1024),
      'peakRssMb': ProcessInfo.maxRss ~/ (1024 * 1024),
      if (details != null) ...details,
      if (error != null)
        'error': error.length > 300 ? error.substring(0, 300) : error,
    };
    _entries.add(entry);
    debugPrint('$benchLogTag ${jsonEncode(entry)}', wrapWidth: null);
  }

  Future<void> writeSummary() async {
    final summary = jsonEncode({'device': device, 'steps': _entries});
    debugPrint('$benchLogTag-SUMMARY $summary', wrapWidth: null);
    try {
      final folder = await getExternalStorageDirectory();
      if (folder == null) return;
      await File('${folder.path}${Platform.pathSeparator}'
              'postdee-bench-results.json')
          .writeAsString(summary, flush: true);
    } catch (error) {
      debugPrint('$benchLogTag could not write the summary file: $error');
    }
  }
}

Future<String> _property(String name) async {
  try {
    final result = await Process.run('getprop', [name]);
    return '${result.stdout}'.trim();
  } catch (_) {
    return '';
  }
}

Future<int?> _memInfoMb(String key) async {
  try {
    final lines = await File('/proc/meminfo').readAsLines();
    for (final line in lines) {
      if (!line.startsWith('$key:')) continue;
      final kilobytes = int.tryParse(line.split(RegExp(r'\s+'))[1]);
      return kilobytes == null ? null : kilobytes ~/ 1024;
    }
  } catch (_) {}
  return null;
}

/// The phone model, chip, Android version and memory, for the report.
Future<Map<String, Object?>> readBenchDevice() async => {
      'manufacturer': await _property('ro.product.manufacturer'),
      'model': await _property('ro.product.model'),
      'device': await _property('ro.product.device'),
      'soc': [
        await _property('ro.soc.manufacturer'),
        await _property('ro.soc.model'),
      ].where((part) => part.isNotEmpty).join(' '),
      'board': await _property('ro.board.platform'),
      'android': await _property('ro.build.version.release'),
      'sdk': await _property('ro.build.version.sdk'),
      'cpuCores': Platform.numberOfProcessors,
      'ramMb': await _memInfoMb('MemTotal'),
      'freeRamMb': await _memInfoMb('MemAvailable'),
      'buildMode': kReleaseMode
          ? 'release'
          : kProfileMode
              ? 'profile'
              : 'debug',
    };
