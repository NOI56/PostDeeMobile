import 'dart:async';

/// A problem the app handled and kept working through, sent to the error
/// reports so a problem seen only on some phones can be traced (owner report
/// 2026-12-18: an older Samsung could not open a clip's preview that a POCO
/// opened, and nothing told us why).
///
/// [details] holds bounded technical labels only: never a file path, a file
/// name, a caption, an account or any other member content.
class PostDeeHandledProblem implements Exception {
  const PostDeeHandledProblem(this.kind, this.details);

  /// A stable snake_case name, such as `preview_open_failed`.
  final String kind;
  final Map<String, String> details;

  @override
  String toString() => [
        'PostDeeHandledProblem($kind)',
        for (final entry in details.entries) '${entry.key}=${entry.value}',
      ].join(' ');
}

typedef HandledProblemRecorder = Future<void> Function(
  PostDeeHandledProblem problem,
  StackTrace stackTrace,
);

/// Where handled problems go: the crash reports' non-fatal list when Firebase
/// monitoring runs (`configurePostDeeFirebaseMonitoring`), nowhere otherwise.
class PostDeeHandledProblems {
  PostDeeHandledProblems._();

  static HandledProblemRecorder? _recorder;

  static bool get isConfigured => _recorder != null;

  /// Sets where problems go; null sends them nowhere.
  static void configure(HandledProblemRecorder? recorder) =>
      _recorder = recorder;

  /// Sends [problem] when reports are on. Never throws: a report must not
  /// change what the member sees.
  static Future<void> report(PostDeeHandledProblem problem) async {
    final recorder = _recorder;
    if (recorder == null) return;
    try {
      await recorder(problem, StackTrace.current);
    } catch (_) {
      // Monitoring is best effort.
    }
  }
}
