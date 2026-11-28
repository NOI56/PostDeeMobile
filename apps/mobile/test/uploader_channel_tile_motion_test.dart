import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/shared/postdee_spring_motion.dart';
import 'package:postdee_mobile/features/uploader/uploader_channel_tile_motion.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('uploader-channel-tile-capture');

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Finder _tile(String platform) =>
    find.byKey(ValueKey('uploader-platform-$platform'));

Finder _markOf(String platform) => find.descendant(
    of: _tile(platform), matching: find.byType(UploaderChannelTileMark));

double _markScale(WidgetTester tester, String platform) {
  final transform = tester.widget<Transform>(find
      .descendant(
          of: find.descendant(
              of: _markOf(platform), matching: find.byType(PostDeeSpringPop)),
          matching: find.byType(Transform))
      .first);
  return transform.transform.storage[0];
}

/// The current mark's fade (the first [PostDeeFade] in the mark).
double _markOpacity(WidgetTester tester, String platform) => tester
    .widget<PostDeeFade>(find
        .descendant(of: _markOf(platform), matching: find.byType(PostDeeFade))
        .first)
    .opacity;

int _fadesIn(String platform) => find
    .descendant(of: _markOf(platform), matching: find.byType(PostDeeFade))
    .evaluate()
    .length;

bool _selected(String platform) => find
    .descendant(
        of: _tile(platform), matching: find.byIcon(Icons.check_circle_rounded))
    .evaluate()
    .isNotEmpty;

Future<void> _openChannels(WidgetTester tester,
    {bool reducedMotion = false, bool dark = false}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final previousMode = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  addTearDown(() => AppTheme.applyThemeMode(previousMode));
  final directory = Directory.systemTemp.createTempSync('postdee-tile-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final video = File('${directory.path}/clip.mp4')..writeAsBytesSync([1, 2, 3]);
  await tester.pumpWidget(RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reducedMotion),
          child: child!),
      home: Scaffold(
        body: UploaderScreen(
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          fullScreen: true,
          draftStore: TestPublishDraftStore(),
          loadSocialConnections: () async => const [
            SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                externalAccountId: 'tile-tiktok',
                displayName: 'Tile shop'),
            SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS',
                connected: true,
                externalAccountId: 'tile-youtube',
                displayName: 'Tile shop'),
          ],
          pickVideo: () async => PickedVideoFile(
              name: 'clip.mp4',
              path: video.path,
              sizeBytes: 3,
              width: 1080,
              height: 1920),
          createUpload: (_) async => throw StateError('No upload in tests'),
          createPost: (_) async => throw StateError('No post in tests'),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 2);
  await tester.scrollUntilVisible(_tile('YOUTUBE_SHORTS'), 120,
      scrollable: uploaderMainScroll);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a tap selects at once, cross-fades the mark and pops it once',
      (tester) async {
    await _openChannels(tester);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'nothing moves on first build');
    expect(_markScale(tester, 'TIKTOK'), 1);
    expect(_fadesIn('TIKTOK'), 1, reason: 'one mark at rest');

    await tester.tap(_tile('TIKTOK'));
    await tester.pump();
    expect(_selected('TIKTOK'), isTrue, reason: 'selection is instant');
    await tester.pump(const Duration(milliseconds: 16));
    expect(_fadesIn('TIKTOK'), 2, reason: 'the old mark fades out');
    expect(_markOpacity(tester, 'TIKTOK'), lessThan(1));
    expect(_markScale(tester, 'TIKTOK'), lessThan(1),
        reason: 'the new check pops from below full size');
    expect(_markScale(tester, 'YOUTUBE_SHORTS'), 1,
        reason: 'the other tile does not move');

    await tester.pumpAndSettle();
    expect(_selected('TIKTOK'), isTrue);
    expect(_fadesIn('TIKTOK'), 1);
    expect(_markScale(tester, 'TIKTOK'), 1);
    expect(_markOpacity(tester, 'TIKTOK'), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Unselecting by tap cross-fades back without a pop.
    await tester.tap(_tile('TIKTOK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_selected('TIKTOK'), isFalse,
        reason: 'the leaving check is paint only, not the current mark');
    expect(_fadesIn('TIKTOK'), 2);
    expect(_markScale(tester, 'TIKTOK'), 1);
    await tester.pumpAndSettle();
    expect(_fadesIn('TIKTOK'), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('select all only cross-fades: no mark pops', (tester) async {
    await _openChannels(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey('uploader-select-all-platforms')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('uploader-select-all-platforms')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS']) {
      expect(_selected(platform), isTrue);
      expect(_markOpacity(tester, platform), lessThan(1));
      expect(_markScale(tester, platform), 1);
    }
    await tester.pumpAndSettle();
    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS']) {
      expect(_markOpacity(tester, platform), 1);
      expect(_fadesIn(platform), 1);
    }
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion shows the selected mark at once',
      (tester) async {
    await _openChannels(tester, reducedMotion: true);
    await tester.tap(_tile('TIKTOK'));
    await tester.pump();
    expect(_selected('TIKTOK'), isTrue);
    expect(_fadesIn('TIKTOK'), 1);
    expect(_markOpacity(tester, 'TIKTOK'), 1);
    expect(_markScale(tester, 'TIKTOK'), 1);
  });

  testWidgets('the mark keeps its size, so the tile never moves',
      (tester) async {
    await _openChannels(tester);
    final before = tester.getSize(_tile('YOUTUBE_SHORTS'));
    final markBefore = tester.getSize(_markOf('YOUTUBE_SHORTS'));
    await tester.tap(_tile('YOUTUBE_SHORTS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    // Layout sizes (the press sink is paint only and not measured here).
    expect(tester.getSize(_tile('YOUTUBE_SHORTS')), before);
    expect(tester.getSize(_markOf('YOUTUBE_SHORTS')), markBefore);
    await tester.pumpAndSettle();
  });

  group('UploaderChannelTileMark', () {
    Widget mark({required bool selected, bool tapArea = false}) {
      final icon = UploaderChannelTileMark(
        selected: selected,
        icon: selected
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        color: selected ? AppTheme.accentCyanInk : AppTheme.textMuted,
        size: 24,
      );
      return Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
              child: tapArea ? UploaderChannelTapArea(child: icon) : icon));
    }

    testWidgets('a change that is not a tap never pops', (tester) async {
      await tester.pumpWidget(mark(selected: false));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(mark(selected: true));
      await tester.pump(const Duration(milliseconds: 16));
      final scale = tester
          .widget<Transform>(find.descendant(
              of: find.byType(PostDeeSpringPop),
              matching: find.byType(Transform)))
          .transform
          .storage[0];
      expect(scale, 1);
      expect(find.byType(PostDeeFade), findsNWidgets(2));
      await tester.pumpAndSettle();
      expect(find.byType(PostDeeFade), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a lifted finger far away in time does not pop a later change',
        (tester) async {
      await tester.pumpWidget(mark(selected: false, tapArea: true));
      await tester.tap(find.byType(UploaderChannelTileMark));
      await tester.pumpAndSettle();
      // The selection arrives later, not from that tap.
      await tester.pumpWidget(mark(selected: true, tapArea: true));
      await tester.pump(const Duration(milliseconds: 16));
      final scale = tester
          .widget<Transform>(find.descendant(
              of: find.byType(PostDeeSpringPop),
              matching: find.byType(Transform)))
          .transform
          .storage[0];
      expect(scale, 1);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('captures: tapping a channel, light and dark', (tester) async {
    for (final dark in [false, true]) {
      await _fonts(tester);
      await _openChannels(tester, dark: dark);
      final theme = dark ? 'dark' : 'light';
      await _capture(tester, 'a-channel-$theme-0-before');
      await tester.tap(_tile('YOUTUBE_SHORTS'));
      await tester.pump();
      await tester.pump(PostDeeMotion.stateChange ~/ 2);
      await _capture(tester, 'a-channel-$theme-1-half');
      await tester.pumpAndSettle();
      await _capture(tester, 'a-channel-$theme-2-settled');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
}
