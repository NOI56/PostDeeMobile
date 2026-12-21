import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'video_scrubbing.dart';

/// How long [clipEditSeekAndShow] waits, after a seek returns, for the player
/// to say it is fetching the picture. Android says so; other players finish
/// the seek before it returns, so they do not wait.
Duration get clipEditSeekStartGrace =>
    defaultTargetPlatform == TargetPlatform.android
        ? const Duration(milliseconds: 50)
        : Duration.zero;

/// Seeks [player] to [target] and waits until it has drawn the picture there:
/// until the buffering the seek starts has ended, at most [pictureLimit]. A
/// player that has not started buffering [startGrace] after the seek returns
/// has drawn it. [onWait] gets, before the seek is sent, a callback that ends
/// the wait early.
Future<void> clipEditSeekAndShow(
  VideoPlayerController player,
  Duration target, {
  required Duration startGrace,
  Duration pictureLimit = const Duration(seconds: 2),
  void Function(VoidCallback endWait)? onWait,
}) async {
  final shown = Completer<void>();
  var fetching = false;
  Timer? timer;
  void finish() {
    timer?.cancel();
    if (!shown.isCompleted) shown.complete();
  }

  void startFetching() {
    fetching = true;
    timer?.cancel();
    timer = Timer(pictureLimit, finish);
  }

  void listener() {
    final value = player.value;
    if (value.hasError) {
      finish();
    } else if (value.isBuffering) {
      if (!fetching) startFetching();
    } else if (fetching) {
      finish();
    }
  }

  // Still fetching an earlier picture: this seek ends with the same
  // buffering, so wait for its end.
  if (player.value.isBuffering) startFetching();
  onWait?.call(finish);
  player.addListener(listener);
  try {
    await player.seekTo(target);
    if (!shown.isCompleted && !fetching) {
      if (startGrace <= Duration.zero) {
        finish();
      } else {
        timer = Timer(startGrace, finish);
      }
    }
    await shown.future;
  } finally {
    timer?.cancel();
    player.removeListener(listener);
  }
}

/// Shows the newest picture the clip editor wants, one seek at a time.
///
/// While the strip or a trim handle moves, the editor wants a new picture on
/// every frame. Android's player starts a seek over whenever the next one
/// arrives, so seeking on every move drew nothing until the finger stopped
/// (owner, POCO M6 Pro, 2026-12-04). Here each seek waits until the player has
/// drawn its picture (its buffering ends) before the newest wanted time is
/// sent, so pictures keep coming during the drag and the last one is exact.
/// The cover picker's frame slider uses it the same way (owner, 2026-12-06).
///
/// A seek asked for during a drag (`scrub: true`) runs with the player's
/// scrubbing mode on (see `video_scrubbing.dart`), so each picture costs
/// less; the next plain seek turns it off first and lands on the exact frame
/// (owner, 2026-12-16: dragging still did not feel smooth).
class ClipEditSeekQueue {
  ClipEditSeekQueue({
    required this.playerFor,
    required this.isActive,
    Duration? startGrace,
    this.pictureLimit = const Duration(seconds: 2),
    VideoScrubbingSwitch? scrubbing,
  })  : startGrace = startGrace ?? clipEditSeekStartGrace,
        _scrubbing = VideoScrubbingMode(change: scrubbing);

  /// The ready player for a source, or null while it loads or after it is
  /// let go.
  final VideoPlayerController? Function(String sourceId) playerFor;

  /// False once the editor has closed or another account signed in.
  final bool Function() isActive;

  /// How long to wait, after a seek returns, for the player to say it is
  /// fetching the picture. Android says so; other players finish the seek
  /// before it returns, so they do not wait.
  final Duration startGrace;

  /// The longest wait for one picture, so a player that never reports it
  /// does not hold the next seek back for good.
  final Duration pictureLimit;

  final VideoScrubbingMode _scrubbing;

  (String, Duration, bool)? _wanted;
  bool _busy = false;
  bool _disposed = false;
  String? _waitingSourceId;
  VoidCallback? _endWait;

  /// Asks for the picture at [target] of [sourceId]; only the newest ask is
  /// kept. [scrub] marks a seek of a drag still under way. Call [drain] once
  /// the source's player is ready.
  void want(String sourceId, Duration target, {bool scrub = false}) {
    if (_disposed) return;
    _wanted = (sourceId, target, scrub);
    // A seek on another player does not undo this one, so stop waiting.
    if (_waitingSourceId != null && _waitingSourceId != sourceId) {
      _endWait?.call();
    }
  }

  /// Sends the wanted seeks one at a time until none is left.
  Future<void> drain() async {
    if (_busy) return;
    _busy = true;
    try {
      while (_wanted != null && !_disposed && isActive()) {
        final (sourceId, target, scrub) = _wanted!;
        _wanted = null;
        final player = playerFor(sourceId);
        if (player == null) continue;
        await _scrubbing.scrubWith(scrub ? player : null);
        try {
          await _seekAndWait(sourceId, player, target);
        } catch (_) {
          // A failed seek keeps the last picture.
        }
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _seekAndWait(
      String sourceId, VideoPlayerController player, Duration target) async {
    VoidCallback? endWait;
    try {
      await clipEditSeekAndShow(player, target,
          startGrace: startGrace, pictureLimit: pictureLimit, onWait: (end) {
        endWait = end;
        _waitingSourceId = sourceId;
        _endWait = end;
      });
    } finally {
      if (endWait != null && identical(_endWait, endWait)) {
        _endWait = null;
        _waitingSourceId = null;
      }
    }
  }

  /// Turns scrubbing mode off, for example before playing.
  Future<void> stopScrubbing() => _scrubbing.stop();

  /// Drops the wanted seek and ends any wait, before the players go.
  void dispose() {
    _disposed = true;
    _wanted = null;
    _scrubbing.forget();
    _endWait?.call();
  }
}
