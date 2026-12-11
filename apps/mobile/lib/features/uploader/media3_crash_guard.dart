import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/monitoring/postdee_analytics.dart';

/// Keeps one phone off Android's Media3 engine after the app died while a
/// Media3 job ran.
///
/// A Media3 job that fails is caught and FFmpeg makes the file instead, but
/// a crash inside the phone's video codec ends the whole app (an OPPO A38 did
/// on Test Lab on 2026-12-11), and the kill switch only changes with a new
/// release. So every Media3 job leaves a small "running" file in the app
/// support folder while it runs. A file still there when the app starts again
/// means the app died during that job. One such run may be Android ending the
/// app in the background or the seller closing it, so after the second
/// ([media3CrashGuardStrikes]) this app build stops using Media3 on this
/// phone, and every render and split goes straight to FFmpeg, slower
/// but working. A new app build tries Media3 again. Running files written by
/// another build are dropped without blocking, because installing an update
/// also ends the app.
///
/// Every step fails open: when the folder cannot be used, Media3 runs as it
/// did before the guard existed.
/// Runs of one app build that must end during a Media3 job before that
/// build stops using Media3 on the phone.
const media3CrashGuardStrikes = 2;

class Media3CrashGuard {
  Media3CrashGuard({
    Future<Directory> Function()? folder,
    Future<String> Function()? build,
    void Function(int unfinishedJobs)? onBlocked,
  })  : _folder = folder ?? _defaultFolder,
        _build = build ?? _defaultBuild,
        _onBlocked = onBlocked ?? _logBlocked;

  /// The guard the app's Media3 entry points use.
  static final instance = Media3CrashGuard();

  static const _runningPrefix = 'running-';
  static const _strikesName = 'strikes';

  final Future<Directory> Function() _folder;
  final Future<String> Function() _build;
  final void Function(int unfinishedJobs) _onBlocked;

  Future<_GuardState?>? _state;
  var _sequence = 0;

  /// Whether Media3 may run on this phone. The first call in each run of the
  /// app turns running files left by an earlier run of this build into a
  /// block.
  Future<bool> allowsMedia3() async {
    final state = await (_state ??= _load());
    if (state == null) return true;
    return !state.blocked;
  }

  /// Records a Media3 job as running until [Media3RunningJob.end]. Call it
  /// only after [allowsMedia3] said yes.
  Future<Media3RunningJob> begin() async {
    final state = await (_state ??= _load());
    if (state == null) return const Media3RunningJob._(null);
    _sequence += 1;
    final file = File('${state.folder.path}${Platform.pathSeparator}'
        '$_runningPrefix${DateTime.now().microsecondsSinceEpoch}-$_sequence');
    try {
      await file.writeAsString(state.build, flush: true);
      return Media3RunningJob._(file);
    } catch (_) {
      return const Media3RunningJob._(null);
    }
  }

  Future<_GuardState?> _load() async {
    try {
      final folder = await _folder();
      await folder.create(recursive: true);
      final build = await _build();
      var unfinished = 0;
      final entries = await folder.list().toList();
      for (final entry in entries) {
        if (entry is! File) continue;
        final name = entry.uri.pathSegments.last;
        if (!name.startsWith(_runningPrefix)) continue;
        if (await _readQuietly(entry) == build) unfinished += 1;
        await _deleteQuietly(entry);
      }
      // Strikes count the runs of this build that ended during a Media3 job.
      // One may be Android ending the app in the background or the seller
      // closing it, so only the second blocks Media3.
      final strikesFile =
          File('${folder.path}${Platform.pathSeparator}$_strikesName');
      var strikes = 0;
      final saved = (await _readQuietly(strikesFile))?.split(' ');
      if (saved != null && saved.length == 2 && saved.first == build) {
        strikes = int.tryParse(saved.last) ?? 0;
      }
      if (unfinished > 0) {
        strikes += 1;
        await strikesFile.writeAsString('$build $strikes', flush: true);
        if (strikes == media3CrashGuardStrikes) _onBlocked(unfinished);
      } else if (strikes == 0) {
        // A new build tries Media3 again.
        await _deleteQuietly(strikesFile);
      }
      final blocked = strikes >= media3CrashGuardStrikes;
      return _GuardState(folder: folder, build: build, blocked: blocked);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _readQuietly(File file) async {
    try {
      return (await file.readAsString()).trim();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } catch (_) {/* Already gone. */}
  }

  static Future<Directory> _defaultFolder() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}media3-guard');
  }

  static Future<String> _defaultBuild() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  }

  static void _logBlocked(int unfinishedJobs) {
    if (!kReleaseMode) {
      debugPrint('PostDee Media3 crash guard: the app ended during '
          '$unfinishedJobs Media3 job(s); this build now uses FFmpeg only');
    }
    unawaited(PostDeeAnalytics.instance
        .logMedia3CrashGuard(unfinishedJobs: unfinishedJobs));
  }
}

class _GuardState {
  const _GuardState({
    required this.folder,
    required this.build,
    required this.blocked,
  });

  final Directory folder;
  final String build;
  final bool blocked;
}

/// One Media3 job's running file; [end] removes it once the job answered.
class Media3RunningJob {
  const Media3RunningJob._(this._file);

  final File? _file;

  Future<void> end() async {
    final file = _file;
    if (file == null) return;
    try {
      await file.delete();
    } catch (_) {/* Already gone. */}
  }
}
