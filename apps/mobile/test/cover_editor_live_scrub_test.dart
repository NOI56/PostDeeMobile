import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// Uses the same native seam as the accepted preview test fake.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'cover_editor_english_test.dart'
    show CoverEnglishFixture, revealCoverEnglish;

Duration _ms(int milliseconds) => Duration(milliseconds: milliseconds);

void main() {
  testWidgets('the cover picture follows the slider, one seek at a time',
      (tester) async {
    // Owner, POCO M6 Pro, 2026-12-06: the cover picture stayed on the old
    // frame until the finger stopped. Android starts a seek over when the
    // next one arrives, so a new seek every 100 ms never drew a picture.
    final fixture = CoverEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    final native = fixture.native;
    expect(native.seeks, isEmpty);

    Future<void> fetching(bool fetching) async {
      native.events[1]!.add(VideoEvent(
          eventType: fetching
              ? VideoEventType.bufferingStart
              : VideoEventType.bufferingEnd));
      await tester.pump();
    }

    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);

    tester.widget<Slider>(frame).onChangeStart!(2000);
    await tester.pump();
    expect(native.seeks, [_ms(2000)], reason: 'the first move seeks at once');
    await fetching(true);

    // The finger keeps moving while the player fetches that picture.
    for (final value in [3000.0, 4000.0, 5000.0]) {
      tester.widget<Slider>(frame).onChanged!(value);
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.widget<Slider>(frame).value, 5000);
    expect(native.seeks, [_ms(2000)],
        reason: 'another seek now would restart the fetch on Android');

    // The picture is drawn: the newest frame goes next, the ones between are
    // skipped.
    await fetching(false);
    expect(native.seeks, [_ms(2000), _ms(5000)]);

    await fetching(true);
    tester.widget<Slider>(frame).onChangeEnd!(6500);
    await tester.pump();
    expect(native.seeks.last, _ms(5000));
    await fetching(false);
    expect(native.seeks, [_ms(2000), _ms(5000), _ms(6500)],
        reason: 'the frame under the lifted finger is shown exactly');
    await fetching(true);
    await fetching(false);
    expect(native.seeks, hasLength(3));
    expect(tester.widget<Slider>(frame).value, 6500);
    expect(fixture.requests, isEmpty);
  });

  testWidgets('a player that never reports fetching still gets each frame',
      (tester) async {
    final fixture = CoverEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    final native = fixture.native;
    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);

    tester.widget<Slider>(frame).onChangeStart!(1000);
    await tester.pump();
    tester.widget<Slider>(frame).onChanged!(8000);
    // The short wait for the player to start fetching runs out.
    await tester.pump(const Duration(milliseconds: 60));
    expect(native.seeks, [_ms(1000), _ms(8000)]);
    tester.widget<Slider>(frame).onChangeEnd!(9000);
    await tester.pump(const Duration(milliseconds: 60));
    expect(native.seeks.last, _ms(9000));
    await tester.pump(const Duration(milliseconds: 60));
  });
}
