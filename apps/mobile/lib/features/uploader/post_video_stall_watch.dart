import 'dart:async';

import 'package:video_player/video_player.dart';

/// Shown, in Thai, when a clip viewer asked to play but the clip never
/// moved. Its English text is [postVideoStalledEnglish]; both are in every
/// interface language's catalog.
const postVideoStalledThai =
    'คลิปยังไม่เล่น ถ้ากำลังคุยสายอยู่ ให้วางสายแล้วกดเล่นอีกครั้ง';
const postVideoStalledEnglish =
    "The video didn't start. If you're on a call, end it and tap play again.";

/// Watches a clip after play is asked.
///
/// The video plugin reports playing as soon as play is asked, even when
/// Android keeps the clip still because a phone or video call holds the
/// sound (owner, 2026-12-14). A playing clip that has not moved for
/// [interval], and is not loading, calls [onStalled] once so the viewer can
/// pause it and explain, instead of looking frozen.
class PostVideoStallWatch {
  PostVideoStallWatch({
    required this.onStalled,
    this.interval = const Duration(seconds: 3),
  });

  final void Function() onStalled;
  final Duration interval;
  Timer? _timer;

  /// Starts watching [controller], replacing any earlier watch. The watch
  /// ends quietly once [active] says no or the clip stops playing; while
  /// [holding] says yes (the seller is dragging the seek bar) it waits.
  void watch(
    VideoPlayerController controller, {
    required bool Function() active,
    bool Function()? holding,
  }) {
    stop();
    var last = controller.value.position;
    late final Timer timer;
    timer = Timer.periodic(interval, (_) {
      final value = controller.value;
      if (!active() || !value.isPlaying) {
        _end(timer);
        return;
      }
      if ((holding?.call() ?? false) ||
          value.isBuffering ||
          value.position != last) {
        last = value.position;
        return;
      }
      _end(timer);
      onStalled();
    });
    _timer = timer;
  }

  void _end(Timer timer) {
    timer.cancel();
    if (identical(_timer, timer)) _timer = null;
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
