import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'video_scrubbing.dart';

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
  })  : startGrace = startGrace ??
            (defaultTargetPlatform == TargetPlatform.android
                ? const Duration(milliseconds: 50)
                : Duration.zero),
        scrubbing = scrubbing ?? videoScrubbingSwitch;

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

  /// Turns a player's scrubbing mode on or off; null on players without it.
  final VideoScrubbingSwitch? scrubbing;

  (String, Duration, bool)? _wanted;
  bool _busy = false;
  bool _disposed = false;
  VideoPlayerController? _scrubbingPlayer;
  bool _scrubbingRefused = false;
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
        await _scrubWith(scrub ? player : null);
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
    _waitingSourceId = sourceId;
    _endWait = finish;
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
      if (identical(_endWait, finish)) {
        _endWait = null;
        _waitingSourceId = null;
      }
    }
  }

  /// Turns scrubbing mode off, for example before playing.
  Future<void> stopScrubbing() => _scrubWith(null);

  /// Leaves scrubbing mode on for [player] only (none when null).
  Future<void> _scrubWith(VideoPlayerController? player) async {
    final turnOn = player != null && !_scrubbingRefused;
    final previous = _scrubbingPlayer;
    if (identical(previous, turnOn ? player : null)) return;
    final change = scrubbing;
    if (change == null) return;
    _scrubbingPlayer = turnOn ? player : null;
    if (previous != null) await _switch(change, previous, false);
    if (turnOn && !await _switch(change, player, true)) {
      // This phone or player has no scrubbing mode: plain seeks from now on.
      _scrubbingRefused = true;
      if (identical(_scrubbingPlayer, player)) _scrubbingPlayer = null;
    }
  }

  static Future<bool> _switch(VideoScrubbingSwitch change,
      VideoPlayerController player, bool on) async {
    try {
      return await change(player, on).timeout(const Duration(seconds: 1));
    } catch (_) {
      return false;
    }
  }

  /// Drops the wanted seek and ends any wait, before the players go.
  void dispose() {
    _disposed = true;
    _wanted = null;
    _scrubbingPlayer = null;
    _endWait?.call();
  }
}
