import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_guide_art.dart';
import 'package:postdee_mobile/features/platforms/connect_guide_sheet.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';

// The connect guide's picture (owner-approved "Moving art" place 4,
// 2026-11-28): once the sheet has opened, a line draws from PostDee to the
// channel, a check pops on the channel, and the step numbers light in turn.

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('connect-guide-art-capture');
const _openKey = ValueKey('open-connect-guide');

/// Long enough for the sheet route to finish opening.
const _sheetOpen = Duration(milliseconds: 400);

Finder _key(String value) => find.byKey(ValueKey(value));

class _Opener {
  final results = <bool>[];
}

Widget _app(
  _Opener opener, {
  SocialPlatform platform = SocialPlatform.tiktok,
  bool dark = false,
  bool reduceMotion = false,
  double scale = 1,
}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              key: _openKey,
              onPressed: () async => opener.results.add(
                  await showConnectGuideSheet(
                      context: context,
                      platform: platform,
                      returnsAutomatically: true)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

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

Future<void> _images(WidgetTester tester) async {
  final context = tester.element(find.byKey(_openKey));
  await tester.runAsync(() async {
    for (final path in [
      'assets/images/brand/postdee_mark.png',
      'assets/images/platforms/tiktok.png',
      'assets/images/platforms/youtube_shorts.png',
      'assets/images/platforms/instagram_reels.png',
      'assets/images/platforms/facebook_reels.png',
    ]) {
      await precacheImage(AssetImage(path), context);
    }
  });
}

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

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Opens the sheet and pumps until its route has finished opening; the beat
/// starts on the next frame.
Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byKey(_openKey));
  await tester.pump();
  await tester.pump(_sheetOpen);
  await tester.pump();
}

double _drawn(WidgetTester tester) =>
    tester.getSize(find.byKey(ConnectGuideArt.fillKey)).width /
    tester.getSize(find.byKey(ConnectGuideArt.trackKey)).width;

Color _markColor(WidgetTester tester, int step) =>
    (tester.widget<Container>(_key('connect-guide-step-$step-mark')).decoration
            as BoxDecoration)
        .color!;

Color _numberColor(WidgetTester tester, int step) => tester
    .widget<Text>(find.descendant(
        of: _key('connect-guide-step-$step-mark'), matching: find.byType(Text)))
    .style!
    .color!;

bool _same(Color a, Color b) =>
    (a.a - b.a).abs() < 0.005 &&
    (a.r - b.r).abs() < 0.005 &&
    (a.g - b.g).abs() < 0.005 &&
    (a.b - b.b).abs() < 0.005;

bool _lit(WidgetTester tester, int step) =>
    _same(_markColor(tester, step), AppTheme.actionBackground) &&
    _same(_numberColor(tester, step), AppTheme.onDarkPrimary);

bool _mint(WidgetTester tester, int step) =>
    _same(_markColor(tester, step), AppTheme.mint) &&
    _same(_numberColor(tester, step), AppTheme.accentCyanInk);

Size _stepMarkSize(WidgetTester tester, int step) =>
    tester.getSize(_key('connect-guide-step-$step-mark'));

void _expectSettled(WidgetTester tester) {
  expect(_drawn(tester), 1);
  expect(find.byKey(ConnectGuideArt.dotKey), findsNothing);
  expect(find.byKey(ConnectGuideArt.badgeKey), findsOneWidget);
  for (final step in [1, 2, 3]) {
    expect(_mint(tester, step), isTrue, reason: 'step $step');
  }
}

void main() {
  test('the beat lights 1, 2, 3 in order and ends on the settled picture', () {
    final total = ConnectGuideBeat.totalMs;
    expect(ConnectGuideBeat.total, lessThan(const Duration(seconds: 2)));
    // Step 1 alone, then step 2 while the line draws, then step 3 at the
    // check, then all mint.
    expect(ConnectGuideBeat.stepLightAt(0, 300), 1);
    expect(ConnectGuideBeat.trackAt(300), 0);
    final midDraw =
        (ConnectGuideBeat.drawStartMs + ConnectGuideBeat.arrivalMs) / 2;
    expect(ConnectGuideBeat.stepLightAt(1, midDraw), 1);
    expect(ConnectGuideBeat.stepLightAt(0, midDraw), 0);
    expect(ConnectGuideBeat.dotOpacityAt(midDraw), 1);
    expect(ConnectGuideBeat.stepLightAt(2, ConnectGuideBeat.arrivalMs + 200), 1);
    expect(ConnectGuideBeat.badgeShownAt(ConnectGuideBeat.arrivalMs), isTrue);
    expect(ConnectGuideBeat.dotOpacityAt(ConnectGuideBeat.arrivalMs), 0);
    for (final index in [0, 1, 2]) {
      expect(ConnectGuideBeat.stepLightAt(index, total), 0);
    }
    expect(ConnectGuideBeat.trackAt(total), 1);
    expect(ConnectGuideBeat.msAt(1), total);
  });

  testWidgets('plays once after the sheet opens and settles with no frames',
      (tester) async {
    _phone(tester);
    final opener = _Opener();
    await tester.pumpWidget(_app(opener));
    await tester.pumpAndSettle();

    // The home screen has no picture and schedules nothing.
    expect(find.byKey(ConnectGuideArt.groundKey), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.tap(find.byKey(_openKey));
    await tester.pump();
    // While the sheet slides in, the picture waits at its start.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(ConnectGuideArt.groundKey), findsOneWidget);
    expect(_drawn(tester), 0);
    expect(find.byKey(ConnectGuideArt.badgeKey), findsNothing);
    for (final step in [1, 2, 3]) {
      expect(_mint(tester, step), isTrue, reason: 'step $step');
    }
    await tester.pump(_sheetOpen);
    await tester.pump();

    final sizes = [for (final step in [1, 2, 3]) _stepMarkSize(tester, step)];
    final artSize = tester.getSize(find.byKey(ConnectGuideArt.groundKey));

    // Step 1 alone.
    await tester.pump(const Duration(milliseconds: 300));
    expect(_lit(tester, 1), isTrue);
    expect(_mint(tester, 2), isTrue);
    expect(_drawn(tester), 0);

    // Step 2 while the line draws, with the dot on its head.
    await tester.pump(const Duration(milliseconds: 300)); // 600 ms
    expect(_lit(tester, 2), isTrue);
    expect(_mint(tester, 1), isTrue);
    expect(_drawn(tester), inExclusiveRange(0.2, 1));
    expect(find.byKey(ConnectGuideArt.dotKey), findsOneWidget);
    expect(find.byKey(ConnectGuideArt.badgeKey), findsNothing);

    // Arrival: the dot is gone, the check pops, step 3 lights.
    await tester.pump(const Duration(milliseconds: 700)); // 1300 ms
    expect(_drawn(tester), 1);
    expect(find.byKey(ConnectGuideArt.dotKey), findsNothing);
    expect(find.byKey(ConnectGuideArt.badgeKey), findsOneWidget);
    expect(_lit(tester, 3), isTrue);
    expect(_mint(tester, 2), isTrue);

    await tester.pumpAndSettle();
    _expectSettled(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Paint only: nothing changed size on the way.
    for (final step in [1, 2, 3]) {
      expect(_stepMarkSize(tester, step), sizes[step - 1]);
    }
    expect(tester.getSize(find.byKey(ConnectGuideArt.groundKey)), artSize);
    expect(artSize.height, ConnectGuideArt.height);

    // It plays once: nothing more happens while the sheet stays open.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.hasScheduledFrame, isFalse);
    _expectSettled(tester);
  });

  testWidgets('reduced motion shows the settled picture at once',
      (tester) async {
    _phone(tester);
    final opener = _Opener();
    await tester.pumpWidget(_app(opener, reduceMotion: true));
    await tester.tap(find.byKey(_openKey));
    await tester.pump();
    _expectSettled(tester);
    await tester.pumpAndSettle();
    _expectSettled(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('closing mid-way stops cleanly and returns false',
      (tester) async {
    _phone(tester);
    final opener = _Opener();
    await tester.pumpWidget(_app(opener));
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_lit(tester, 2), isTrue);

    await tester.tap(_key('connect-guide-close'));
    await tester.pumpAndSettle();
    expect(_key('connect-guide-sheet'), findsNothing);
    expect(opener.results, [false]);
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('Continue works mid-way and returns true', (tester) async {
    _phone(tester);
    final opener = _Opener();
    await tester.pumpWidget(_app(opener));
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 200));

    await tester.ensureVisible(_key('connect-guide-continue'));
    await tester.tap(_key('connect-guide-continue'));
    await tester.pumpAndSettle();
    expect(_key('connect-guide-sheet'), findsNothing);
    expect(opener.results, [true]);
  });

  testWidgets('the picture is hidden from screen readers; steps read as before',
      (tester) async {
    final semantics = tester.ensureSemantics();
    _phone(tester);
    final opener = _Opener();
    await tester.pumpWidget(_app(opener));
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 600));

    // Only the header's own text names the channel; the art's logo and the
    // header logo say nothing.
    expect(find.bySemanticsLabel('TikTok logo'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'^1\. หน้าเชื่อมต่อจะเปิดขึ้นมา$')),
        findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^2\. ')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^3\. ')), findsOneWidget);
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  for (final platform in [
    SocialPlatform.tiktok,
    SocialPlatform.youtubeShorts,
    SocialPlatform.instagramReels,
    SocialPlatform.facebookReels,
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
          'draws ${platform.label} in the ${dark ? 'dark' : 'light'} theme',
          (tester) async {
        _phone(tester);
        await tester.pumpWidget(
            _app(_Opener(), platform: platform, dark: dark));
        await tester.tap(find.byKey(_openKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final channel = find.byKey(ConnectGuideArt.channelKey);
        expect(
            find.descendant(of: channel, matching: find.byType(Image)),
            findsOneWidget);
        expect(
            find.descendant(
                of: find.byKey(ConnectGuideArt.markKey),
                matching: find.byType(Image)),
            findsOneWidget);
        _expectSettled(tester);
      });
    }
  }

  testWidgets('fits 360 x 640 at 2.0x text and Continue scrolls into reach',
      (tester) async {
    _phone(tester);
    final opener = _Opener();
    await tester.pumpWidget(_app(opener, scale: 2));
    await tester.tap(find.byKey(_openKey));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(_key('connect-guide-continue'));
    await tester.pumpAndSettle();
    expect(_key('connect-guide-continue').hitTestable(), findsOneWidget);
    await tester.tap(_key('connect-guide-continue'));
    await tester.pumpAndSettle();
    expect(opener.results, [true]);
  });

  group('captures', () {
    Future<void> prepare(WidgetTester tester, _Opener opener,
        {SocialPlatform platform = SocialPlatform.tiktok,
        bool dark = false}) async {
      _phone(tester);
      await _fonts(tester);
      await tester.pumpWidget(_app(opener, platform: platform, dark: dark));
      await _images(tester);
    }

    testWidgets('TikTok light: start, mid-way, settled', (tester) async {
      final opener = _Opener();
      await prepare(tester, opener);
      await _open(tester);
      await _capture(tester, '1-start');
      // Line about half drawn, step 2 lit.
      final half = ConnectGuideBeat.drawStartMs + 160;
      await tester.pump(Duration(milliseconds: half.round()));
      expect(_drawn(tester), inInclusiveRange(0.4, 0.7));
      expect(_lit(tester, 2), isTrue);
      await _capture(tester, '2-midway');
      await tester.pumpAndSettle();
      _expectSettled(tester);
      await _capture(tester, '3-settled');
    });

    testWidgets('YouTube Shorts light: arrival and settled', (tester) async {
      final opener = _Opener();
      await prepare(tester, opener, platform: SocialPlatform.youtubeShorts);
      await _open(tester);
      await tester.pump(
          Duration(milliseconds: ConnectGuideBeat.arrivalMs.round() + 60));
      await _capture(tester, '4-youtube-arrival');
      await tester.pumpAndSettle();
      await _capture(tester, '5-youtube-settled');
    });

    for (final platform in [
      SocialPlatform.instagramReels,
      SocialPlatform.facebookReels,
      SocialPlatform.tiktok,
    ]) {
      testWidgets('${platform.label} dark: mid-way and settled',
          (tester) async {
        final opener = _Opener();
        await prepare(tester, opener, platform: platform, dark: true);
        await _open(tester);
        await tester.pump(Duration(
            milliseconds: (ConnectGuideBeat.drawStartMs + 160).round()));
        await _capture(tester, '6-dark-${platform.apiValue}-midway');
        await tester.pumpAndSettle();
        await _capture(tester, '7-dark-${platform.apiValue}-settled');
      });
    }

    testWidgets('Instagram light settled', (tester) async {
      final opener = _Opener();
      await prepare(tester, opener, platform: SocialPlatform.instagramReels);
      await _open(tester);
      await tester.pumpAndSettle();
      await _capture(tester, '8-instagram-settled');
    });
  });
}
