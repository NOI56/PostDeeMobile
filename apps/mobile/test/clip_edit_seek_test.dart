import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_seek.dart';
import 'package:postdee_mobile/features/uploader/video_scrubbing.dart';
import 'package:video_player/video_player.dart';

const _grace = Duration(milliseconds: 50);
const _limit = Duration(seconds: 2);

/// A ready player that records seeks; the test says when it is fetching.
class _FakePlayer extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  _FakePlayer(this.seeks)
      : super(const VideoPlayerValue(
            duration: Duration(seconds: 60), isInitialized: true));

  final List<String> seeks;
  late final String name;

  @override
  Future<void> seekTo(Duration position) async {
    seeks.add('$name ${position.inSeconds}');
    value = value.copyWith(position: position);
  }

  set fetching(bool fetching) =>
      value = value.copyWith(isBuffering: fetching);

  @override
  Future<void> dispose() async => super.dispose();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Setup {
  _Setup(this.tester, {this.scrubbing}) {
    for (final name in ['a', 'b']) {
      players[name] = _FakePlayer(seeks)..name = name;
    }
  }

  final WidgetTester tester;
  final VideoScrubbingSwitch? scrubbing;
  final seeks = <String>[];
  final players = <String, _FakePlayer>{};
  var drained = false;
  late final queue = ClipEditSeekQueue(
    playerFor: (sourceId) => players[sourceId],
    isActive: () => true,
    startGrace: _grace,
    pictureLimit: _limit,
    scrubbing: scrubbing,
  );

  void drain() => unawaited(queue.drain().then((_) => drained = true));

  Future<void> fetching(String player, bool fetching) async {
    players[player]!.fetching = fetching;
    await tester.pump();
  }
}

Duration _s(int seconds) => Duration(seconds: seconds);

void main() {
  testWidgets('the next seek waits until the picture is drawn',
      (tester) async {
    // POCO M6 Pro, 2026-12-04: Android starts a seek over when the next one
    // arrives, so seeking on every move of the strip drew nothing until the
    // finger stopped.
    final setup = _Setup(tester);
    final queue = setup.queue;

    queue.want('a', _s(1));
    setup.drain();
    await tester.pump();
    expect(setup.seeks, ['a 1']);

    await setup.fetching('a', true);
    queue
      ..want('a', _s(2))
      ..want('a', _s(3));
    await tester.pump(const Duration(milliseconds: 300));
    // Still drawing 1 s: nothing else is sent, however long it takes.
    expect(setup.seeks, ['a 1']);

    await setup.fetching('a', false);
    // Only the newest wanted time follows.
    expect(setup.seeks, ['a 1', 'a 3']);
    expect(setup.drained, isFalse);

    await setup.fetching('a', true);
    await setup.fetching('a', false);
    expect(setup.drained, isTrue);
    expect(setup.seeks, ['a 1', 'a 3']);
  });

  testWidgets('a player that does not report fetching moves on quickly',
      (tester) async {
    final setup = _Setup(tester);
    final queue = setup.queue;

    queue.want('a', _s(1));
    setup.drain();
    await tester.pump();
    queue.want('a', _s(2));
    await tester.pump(_grace ~/ 2);
    expect(setup.seeks, ['a 1']);

    await tester.pump(_grace);
    expect(setup.seeks, ['a 1', 'a 2']);
    await tester.pump(_grace * 2);
    expect(setup.drained, isTrue);
  });

  testWidgets('a picture that never arrives stops holding the next seek',
      (tester) async {
    final setup = _Setup(tester);
    final queue = setup.queue;

    queue.want('a', _s(1));
    setup.drain();
    await tester.pump();
    await setup.fetching('a', true);
    queue.want('a', _s(2));
    await tester.pump(_limit - const Duration(milliseconds: 100));
    expect(setup.seeks, ['a 1']);

    await tester.pump(const Duration(milliseconds: 200));
    expect(setup.seeks, ['a 1', 'a 2']);
    // The player is still fetching, so the newest seek waits for that end.
    expect(setup.drained, isFalse);
    await setup.fetching('a', false);
    expect(setup.drained, isTrue);
  });

  testWidgets('moving to another clip does not wait for the old picture',
      (tester) async {
    final setup = _Setup(tester);
    final queue = setup.queue;

    queue.want('a', _s(1));
    setup.drain();
    await tester.pump();
    await setup.fetching('a', true);
    queue.want('b', _s(4));
    await tester.pump();
    expect(setup.seeks, ['a 1', 'b 4']);
    await tester.pump(_grace * 2);
    expect(setup.drained, isTrue);
  });

  testWidgets('closing the editor ends the wait and drops the wanted seek',
      (tester) async {
    final setup = _Setup(tester);
    final queue = setup.queue;

    queue.want('a', _s(1));
    setup.drain();
    await tester.pump();
    await setup.fetching('a', true);
    queue.want('a', _s(2));
    queue.dispose();
    await tester.pump();
    expect(setup.drained, isTrue);
    expect(setup.seeks, ['a 1']);
  });

  group('scrubbing mode', () {
    // Owner, 2026-12-16: dragging the frames back and forth did not feel
    // smooth. A drag's seeks run with the player's scrubbing mode on; the
    // last, exact seek runs with it off.
    _Setup scrubbingSetup(WidgetTester tester, {bool works = true}) {
      late _Setup setup;
      setup = _Setup(tester, scrubbing: (player, on) async {
        final name = setup.players.entries
            .firstWhere((entry) => identical(entry.value, player))
            .key;
        setup.seeks.add('${on ? 'on' : 'off'} $name');
        return works;
      });
      return setup;
    }

    testWidgets('is on for a drag and off before the exact frame',
        (tester) async {
      final setup = scrubbingSetup(tester);
      final queue = setup.queue;

      queue.want('a', _s(1), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      queue.want('a', _s(2), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      queue.want('a', _s(3));
      setup.drain();
      await tester.pump(_grace * 2);
      expect(setup.seeks, ['on a', 'a 1', 'a 2', 'off a', 'a 3']);
    });

    testWidgets('moves to the clip under the finger', (tester) async {
      final setup = scrubbingSetup(tester);
      final queue = setup.queue;

      queue.want('a', _s(1), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      queue.want('b', _s(4), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      await queue.stopScrubbing();
      expect(setup.seeks, ['on a', 'a 1', 'off a', 'on b', 'b 4', 'off b']);
    });

    testWidgets('a player without it is not asked again', (tester) async {
      final setup = scrubbingSetup(tester, works: false);
      final queue = setup.queue;

      queue.want('a', _s(1), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      queue.want('a', _s(2), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      queue.want('a', _s(3));
      setup.drain();
      await tester.pump(_grace * 2);
      expect(setup.seeks, ['on a', 'a 1', 'a 2', 'a 3']);
    });

    testWidgets('a phone without the switch seeks as before', (tester) async {
      final setup = _Setup(tester);
      final queue = setup.queue;

      queue.want('a', _s(1), scrub: true);
      setup.drain();
      await tester.pump(_grace * 2);
      await queue.stopScrubbing();
      expect(setup.seeks, ['a 1']);
    });
  });
}
