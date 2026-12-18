import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/cover_frame_stills.dart';
import 'package:postdee_mobile/features/uploader/cover_frame_strip.dart';
import 'package:postdee_mobile/features/uploader/video_strip_stills.dart';
import 'package:video_player/video_player.dart';

import 'cover_editor_english_test.dart'
    show
        CoverEnglishFixture,
        CoverEnglishResult,
        loadCoverEnglishFonts,
        revealCoverEnglish,
        tapCoverEnglish;

final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Future<CoverEnglishFixture> _mount(WidgetTester tester,
    [CoverEnglishFixture? value,
    void Function(CoverEnglishFixture)? setUp]) async {
  final fixture = value ?? CoverEnglishFixture();
  setUp?.call(fixture);
  addTearDown(fixture.dispose);
  addTearDown(() => fixture.close(tester));
  await fixture.mount(tester);
  return fixture;
}

Slider _slider(WidgetTester tester) =>
    tester.widget<Slider>(find.byKey(const ValueKey('cover-frame-slider')));

void main() {
  setUpAll(loadCoverEnglishFonts);

  testWidgets(
      'a clip stored squeezed shows in its real shape, as the cover is made',
      (tester) async {
    // Owner, 2026-12-11: a landscape game clip stored 1080 x 2400 in
    // non-square pixels showed upright and narrow in the cover picker. The
    // player reports the stored size; the composer reads the real one.
    await _mount(tester, null, (fixture) {
      fixture.native.size = const Size(1080, 2400);
      fixture.pictureAspectRatio = 5333 / 2400;
    });
    final picture = tester
        .widget<SizedBox>(find.byKey(const ValueKey('cover-preview-picture')));
    expect(picture.width! / picture.height!, closeTo(5333 / 2400, 1e-6));
    // Like the saved cover, the middle of the wide picture fills the box.
    final fitted = tester.widget<FittedBox>(find.ancestor(
        of: find.byKey(const ValueKey('cover-preview-picture')),
        matching: find.byType(FittedBox)));
    expect(fitted.fit, BoxFit.cover);
  });

  testWidgets('without a known shape the picture keeps the player size',
      (tester) async {
    await _mount(tester, null, (fixture) {
      fixture.native.size = const Size(1080, 2400);
    });
    final picture = tester
        .widget<SizedBox>(find.byKey(const ValueKey('cover-preview-picture')));
    expect(picture.width! / picture.height!, closeTo(1080 / 2400, 1e-6));
  });

  testWidgets('dims what a profile grid tile leaves out, top and bottom',
      (tester) async {
    await _mount(tester);
    final top = find.byKey(const ValueKey('cover-profile-trim-top'));
    final bottom = find.byKey(const ValueKey('cover-profile-trim-bottom'));
    expect(top, findsOneWidget);
    expect(bottom, findsOneWidget);
    final box = tester.getRect(
        find.ancestor(of: top, matching: find.byType(AspectRatio)).first);
    final topRect = tester.getRect(top);
    final bottomRect = tester.getRect(bottom);
    // A 3:4 tile cut from the middle of a 9:16 cover loses 1/8 at each end.
    expect(topRect.height / box.height, closeTo(0.125, 0.005));
    expect(bottomRect.height / box.height, closeTo(0.125, 0.005));
    expect(topRect.top, closeTo(box.top, 0.5));
    expect(bottomRect.bottom, closeTo(box.bottom, 0.5));
    expect(topRect.width, closeTo(box.width, 0.5));
  });

  // Owner request 2026-12-19: the picker looks the same whatever the post's
  // channels are, as it does for TikTok.
  for (final platform in SocialPlatform.values) {
    testWidgets('looks the same as for TikTok with only ${platform.name}',
        (tester) async {
      await _mount(tester, null, (fixture) => fixture.platforms = [platform]);
      expect(
          find.byKey(const ValueKey('cover-preview-picture')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('cover-profile-trim-top')), findsOneWidget);
      expect(find.byKey(const ValueKey('cover-profile-trim-bottom')),
          findsOneWidget);
      await tapCoverEnglish(tester, 'cover-profile-preview-button');
      expect(find.byKey(const ValueKey('cover-profile-preview-screen')),
          findsOneWidget);
    });
  }

  testWidgets('Preview cannot open while the cover is being made',
      (tester) async {
    final gate = Completer<CoverEditorResult>();
    final fixture =
        await _mount(tester, null, (f) => f.processGate = gate.future);
    await tapCoverEnglish(tester, 'cover-save-button', settle: false);
    final preview = find.byKey(const ValueKey('cover-profile-preview-button'));
    // The finished save closes the top page, which must be the picker.
    expect(tester.widget<ButtonStyleButton>(preview).onPressed, isNull);
    final made = CoverEnglishResult(
        design: fixture.requests.single.design,
        durationMs: fixture.requests.single.durationMs);
    gate.complete(made);
    await tester.pumpAndSettle();
    expect(fixture.routeResults.single, same(made));
  });

  testWidgets('the frame strip shows stills and its window follows the frame',
      (tester) async {
    final reads = <(String, int)>[];
    final fixture = await _mount(tester, null, (fixture) {
      fixture.readFrameStill = (file, timeMs) async {
        reads.add((file.path, timeMs));
        return _png;
      };
    });
    await tester.pumpAndSettle();
    expect(reads.map((read) => read.$2).toList()..sort(),
        coverFrameStillTimesMs(20000));
    expect(reads.map((read) => read.$1).toSet(), {fixture.video.path});

    final strip = find.byKey(const ValueKey('cover-frame-strip'));
    await revealCoverEnglish(tester, strip);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('cover-frame-strip-stills')),
            matching: find.byType(Image)),
        findsNWidgets(coverFrameStillCount));
    // The old bar's times are gone with the strip.
    expect(
        find.byKey(const ValueKey('ai-review-time-remaining')), findsNothing);

    final window = find.byKey(const ValueKey('cover-frame-strip-window'));
    final stripRect = tester.getRect(strip);
    expect(tester.getRect(window).left, closeTo(stripRect.left, 0.5));
    expect(
        tester.getSize(window).width, closeTo(coverFrameStripWindowWidth, 0.5));

    // A tap in the middle of the strip picks the middle of the clip: the
    // window's centre sits under the finger.
    await tester.tapAt(stripRect.center);
    await tester.pumpAndSettle();
    final max = _slider(tester).max;
    expect(_slider(tester).value, closeTo(max / 2, max * 0.01));
    expect(tester.getRect(window).center.dx, closeTo(stripRect.center.dx, 1));

    // At the end the window touches the strip's right edge.
    _slider(tester).onChanged!(max);
    _slider(tester).onChangeEnd!(max);
    await tester.pumpAndSettle();
    expect(tester.getRect(window).right, closeTo(stripRect.right, 0.5));
  });

  testWidgets(
      'without a reader of its own the strip asks the phone at the cover size',
      (tester) async {
    // Owner, 2026-12-16: the strip filled slowly. Ten stills of a 20 s clip
    // are 2 s apart, so a key frame up to 1 s away may stand in for each.
    final asked = <NativeVideoStillRequest>[];
    final previousReader = nativeVideoStillReader;
    addTearDown(() {
      nativeVideoStillReader = previousReader;
      resetNativeVideoStillMemory();
    });
    nativeVideoStillReader = (request) async {
      asked.add(request);
      return _png;
    };
    final fixture = await _mount(tester, null, (fixture) {
      fixture.readFrameStill = null;
    });
    await tester.pumpAndSettle();

    // Stills asked while the phone's reader is busy go to FFmpeg (none in
    // tests), so only some reach the phone.
    expect(asked, isNotEmpty);
    expect(coverFrameStillTimesMs(20000),
        containsAll(asked.map((request) => request.frameTimeMs)));
    for (final request in asked) {
      expect(request.path, fixture.video.absolute.path);
      expect(request.width, coverFrameStillWidth);
      expect(request.height, coverFrameStillHeight);
      expect(request.toleranceMs, 1000);
    }
    await revealCoverEnglish(
        tester, find.byKey(const ValueKey('cover-frame-strip')));
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('cover-frame-strip-stills')),
            matching: find.byType(Image)),
        findsNWidgets(coverFrameStillCount));
  });

  testWidgets('Preview shows the chosen frame as a profile grid tile',
      (tester) async {
    await _mount(tester);
    await revealCoverEnglish(
        tester, find.byKey(const ValueKey('cover-frame-slider')));
    _slider(tester).onChanged!(6000);
    _slider(tester).onChangeEnd!(6000);
    await tester.pumpAndSettle();

    await tapCoverEnglish(tester, 'cover-profile-preview-button');
    expect(find.byKey(const ValueKey('cover-profile-preview-screen')),
        findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);
    // Like TikTok's preview: no note and no placeholder tiles.
    expect(find.byKey(const ValueKey('cover-profile-preview-avatar')),
        findsOneWidget);
    final tile = find.byKey(const ValueKey('cover-profile-preview-tile'));
    final size = tester.getSize(tile);
    expect(size.width / size.height, closeTo(3 / 4, 0.01));
    expect(find.descendant(of: tile, matching: find.byType(VideoPlayer)),
        findsOneWidget);
    expect(find.bySemanticsLabel('Cover on your profile'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cover-profile-preview-screen')),
        findsNothing);
    expect(_slider(tester).value, 6000);
  });

  testWidgets('Preview falls back to a strip still when the video cannot play',
      (tester) async {
    await _mount(tester, null, (fixture) {
      fixture.native.failFirstInitialization = true;
      fixture.readFrameStill = (_, __) async => _png;
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cover-preview-failed')), findsOneWidget);
    await tapCoverEnglish(tester, 'cover-profile-preview-button');
    final tile = find.byKey(const ValueKey('cover-profile-preview-tile'));
    expect(find.descendant(of: tile, matching: find.byType(Image)),
        findsOneWidget);
  });

  for (final sample in const [
    (Locale('th'), 'พรีวิว', 'หน้าปกในหน้าโปรไฟล์'),
    (Locale('ja'), 'プレビュー', 'プロフィールでのカバー画像'),
  ]) {
    testWidgets('Preview speaks ${sample.$1.languageCode}', (tester) async {
      await _mount(tester, CoverEnglishFixture(locale: sample.$1));
      final button = find.byKey(const ValueKey('cover-profile-preview-button'));
      expect(find.descendant(of: button, matching: find.text(sample.$2)),
          findsOneWidget);
      await tapCoverEnglish(tester, 'cover-profile-preview-button');
      expect(find.bySemanticsLabel(sample.$3), findsOneWidget);
    });
  }
}
