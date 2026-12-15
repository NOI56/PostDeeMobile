import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_flow.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_localizations.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_step_art.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_clip_art.dart'
    show PostDeeArtClip;
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart'
    show PostDeeBalancedWrap;
import 'package:postdee_mobile/features/shared/postdee_motion.dart'
    show PostDeeFade;
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart';

// The onboarding art is one picture that follows the page position: the
// mint ground, the clip, the week card and one set of four logos are drawn
// once above the pages. These tests pin the settled pictures to what main
// drew per step, check the in-between frames, the one-shot beats, and that
// the text and controls of the flow did not move or change.

const _channels = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
];

Finder _key(String value) => find.byKey(ValueKey(value));

final _story = find.byType(OnboardingStoryArt);
final _content = _key('onboarding-art-content');
final _ground = _key('onboarding-art-ground');
final _card = _key('onboarding-art-card');
final _grid = _key('onboarding-art-channel-grid');
final _clip = _key('onboarding-art-clip');
final _play = _key('onboarding-art-clip-play');
final _scrubber = _key('onboarding-art-clip-scrubber');
final _done = _key('onboarding-art-status-done');
final _waiting = _key('onboarding-art-status-waiting');
final _next = _key('onboarding-next');
final _back = _key('onboarding-back');
final _progress = _key('onboarding-progress');
Finder _logo(SocialPlatform platform) =>
    _key('onboarding-art-logo-${platform.apiValue}');

/// Every key the art carries, for the "one element per key" check.
final _artKeys = [
  'onboarding-art-content',
  'onboarding-art-ground',
  'onboarding-art-card',
  'onboarding-art-channel-grid',
  'onboarding-art-clip',
  'onboarding-art-clip-play',
  'onboarding-art-clip-scrubber',
  'onboarding-art-status-done',
  'onboarding-art-status-waiting',
  for (final channel in _channels) 'onboarding-art-logo-${channel.apiValue}',
  for (var day = 0; day < 7; day++) 'onboarding-art-day-$day',
  for (var day = 0; day < 7; day++) 'onboarding-art-weekday-$day',
];

/// The closest [T] above [of] in the element tree.
T _nearest<T extends Widget>(WidgetTester tester, Finder of) {
  T? found;
  tester.element(of).visitAncestorElements((ancestor) {
    if (ancestor.widget is T) {
      found = ancestor.widget as T;
      return false;
    }
    return true;
  });
  return found!;
}

double _fade(WidgetTester tester, Finder of) =>
    _nearest<PostDeeFade>(tester, of).opacity;

/// [value] without the last bits of floating-point noise, so a part at rest
/// reads exactly 1.
double _clean(double value) => (value * 1e9).roundToDouble() / 1e9;

/// How much larger than its laid-out size [of] is painted.
double _paintedScale(WidgetTester tester, Finder of) =>
    _clean(tester.getRect(of).width / tester.getSize(of).width);

double _playOpacity(WidgetTester tester) =>
    _nearest<Opacity>(tester, _play).opacity;

double _played(WidgetTester tester) => _clean(
    tester.getSize(find.byKey(PostDeeArtClip.playedPartKey)).width /
        tester.getSize(_scrubber).width);

Matcher _sameSize(Size expected) => predicate<Size>(
    (size) =>
        (size.width - expected.width).abs() <= 1e-6 &&
        (size.height - expected.height).abs() <= 1e-6,
    'is $expected');

Color _wednesday(WidgetTester tester) =>
    (tester.widget<Container>(_key('onboarding-art-day-2')).decoration!
            as BoxDecoration)
        .color!;

bool _nothingRunning() => SchedulerBinding.instance.transientCallbackCount == 0;

Matcher _sameRect(Rect expected, [double tolerance = 1e-6]) => predicate<Rect>(
    (rect) =>
        (rect.left - expected.left).abs() <= tolerance &&
        (rect.top - expected.top).abs() <= tolerance &&
        (rect.right - expected.right).abs() <= tolerance &&
        (rect.bottom - expected.bottom).abs() <= tolerance,
    'is $expected');

Widget _host(
  Widget art, {
  required double width,
  bool reduceMotion = false,
  String language = 'en',
}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    theme: AppTheme.light,
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: Center(child: SizedBox(width: width, child: art)),
    ),
  );
}

Future<void> _pumpStory(
  WidgetTester tester, {
  required double page,
  bool settled = true,
  double width = 300,
  double height = 176,
  bool intro = false,
  bool reduceMotion = false,
  Key? key,
}) =>
    tester.pumpWidget(_host(
      OnboardingStoryArt(
        key: key,
        page: page,
        settled: settled,
        height: height,
        intro: intro,
      ),
      width: width,
      reduceMotion: reduceMotion,
    ));

/// The rect of every drawn part, relative to the art's frame.
Map<String, Rect> _pictureRects(WidgetTester tester, Finder frame,
    {required int step, required bool legacy}) {
  final origin = tester.getTopLeft(frame);
  final rects = <String, Rect>{};
  Finder inFrame(Finder finder) =>
      find.descendant(of: frame, matching: finder);
  void add(String name, Finder finder) {
    final found = inFrame(finder);
    final count = found.evaluate().length;
    for (var index = 0; index < count; index++) {
      rects[count == 1 ? name : '$name#$index'] =
          tester.getRect(found.at(index)).shift(-origin);
    }
  }

  add('content', _content);
  if (legacy) {
    add(step < 2 ? 'ground' : 'card', _content);
  } else {
    add('ground', _ground);
    add('card', _card);
  }
  add('grid', _grid);
  add('clip', _clip);
  add('play', _play);
  add('scrubber', _scrubber);
  add('scrubber-part',
      find.descendant(of: _scrubber, matching: find.byType(DecoratedBox)));
  for (final channel in _channels) {
    add('logo-${channel.apiValue}', _logo(channel));
    add('drawn-${channel.apiValue}',
        find.descendant(of: _logo(channel), matching: find.byType(SocialPlatformLogo)));
  }
  for (var day = 0; day < 7; day++) {
    add('day-$day', _key('onboarding-art-day-$day'));
    add('weekday-$day', _key('onboarding-art-weekday-$day'));
  }
  add('done', find.byIcon(Icons.check_circle_outline));
  add('waiting', find.byIcon(Icons.schedule));
  return rects;
}

/// Decorations of the painted surfaces, by name.
Map<String, Object?> _pictureLooks(WidgetTester tester, Finder frame,
    {required int step, required bool legacy}) {
  final looks = <String, Object?>{};
  Finder inFrame(Finder finder) =>
      find.descendant(of: frame, matching: finder);
  void add(String name, Finder finder) {
    if (inFrame(finder).evaluate().isEmpty) return;
    looks[name] = tester.widget<Container>(inFrame(finder)).decoration;
  }

  if (legacy) {
    add(step < 2 ? 'ground' : 'card', _content);
  } else {
    add('ground', _ground);
    add('card', _card);
  }
  for (var day = 0; day < 7; day++) {
    add('day-$day', _key('onboarding-art-day-$day'));
  }
  for (final icon in tester.widgetList<Icon>(inFrame(find.byType(Icon)))) {
    looks['icon-${icon.icon!.codePoint}'] = (icon.size, icon.color);
  }
  for (final text in tester.widgetList<Text>(inFrame(find.byType(Text)))) {
    looks['text-${text.key}'] = (text.data, text.style, text.textAlign);
  }
  for (final logo in tester
      .widgetList<SocialPlatformLogo>(inFrame(find.byType(SocialPlatformLogo)))) {
    looks['logo-${logo.platform.apiValue}'] = (logo.size, logo.flat);
  }
  return looks;
}

/// Text and art positions on main (b71c24b4), measured with the shared
/// onboarding fixture before the art moved out of the pages.
typedef _Box = (double, double, double, double);

Rect _rect(_Box box) => Rect.fromLTRB(box.$1, box.$2, box.$3, box.$4);

/// The space [text] takes in the layout. A PostDeeBalancedWrap keeps that
/// space and only draws the lines a little narrower inside it, so measure
/// the wrap when the text has one.
Rect _textSlot(WidgetTester tester, Finder text) {
  final wrap = find.ancestor(of: text, matching: find.byType(PostDeeBalancedWrap));
  return tester.getRect(wrap.evaluate().isEmpty ? text : wrap.first);
}

const _mainLayouts = [
  (
    size: Size(412, 915),
    language: 'th',
    scale: 1.0,
    art: (56.0, 259.0, 356.0, 435.0),
    steps: [
      (
        title: (89.64099884033203, 467.0, 322.35900115966797, 498.0),
        description: (56.0, 510.0, 356.0, 582.0),
        content: (118.0, 259.0, 294.0, 435.0),
      ),
      (
        title: (89.46800231933594, 467.0, 322.53199768066406, 498.0),
        description: (56.0, 510.0, 356.0, 558.0),
        content: (75.32000000000002, 259.0, 336.67999999999995, 435.0),
      ),
      (
        title: (86.81900024414062, 467.0, 325.1809997558594, 498.0),
        description: (56.0, 510.0, 356.0, 558.0),
        content: (56.0, 313.8902857142857, 356.0, 435.0),
      ),
    ],
  ),
  (
    size: Size(412, 915),
    language: 'en',
    scale: 1.0,
    art: (56.0, 243.5, 356.0, 419.5),
    steps: [
      (
        title: (56.0, 451.5, 356.0, 513.5),
        description: (56.0, 525.5, 356.0, 597.5),
        content: (118.0, 243.5, 294.0, 419.5),
      ),
      (
        title: (57.24298095703125, 451.5, 354.75701904296875, 482.5),
        // Step 2 no longer says "9:16" (any clip shape can be posted), so
        // its description is one line shorter.
        description: (56.0, 494.5, 356.0, 542.5),
        content: (75.32000000000002, 243.5, 336.67999999999995, 419.5),
      ),
      (
        title: (73.75299072265625, 451.5, 338.24700927734375, 482.5),
        description: (56.0, 494.5, 356.0, 566.5),
        content: (56.0, 298.3902857142857, 356.0, 419.5),
      ),
    ],
  ),
  (
    size: Size(360, 640),
    language: 'en',
    scale: 1.0,
    art: (30.0, 125.30000000000001, 330.0, 262.70000000000005),
    steps: [
      (
        title: (30.0, 294.70000000000005, 330.0, 356.70000000000005),
        description: (30.0, 368.70000000000005, 330.0, 440.70000000000005),
        content: (111.3, 125.30000000000001, 248.7, 262.70000000000005),
      ),
      (
        title: (
          31.24298095703125,
          294.70000000000005,
          328.75701904296875,
          325.70000000000005
        ),
        description: (30.0, 337.70000000000005, 330.0, 385.70000000000005),
        content: (77.9805, 125.30000000000001, 282.0195, 262.70000000000005),
      ),
      (
        title: (
          47.75299072265625,
          294.70000000000005,
          312.24700927734375,
          325.70000000000005
        ),
        description: (30.0, 337.70000000000005, 330.0, 409.70000000000005),
        content: (30.0, 141.59028571428573, 330.0, 262.70000000000005),
      ),
    ],
  ),
  (
    size: Size(320, 568),
    language: 'th',
    scale: 1.3,
    art: (24.0, 78.0, 296.0, 182.0),
    steps: [
      (
        title: (24.0, 214.0, 296.0, 296.0),
        description: (24.0, 308.0, 296.0, 432.0),
        content: (108.0, 78.0, 212.0, 182.0),
      ),
      (
        title: (24.0, 214.0, 296.0, 296.0),
        description: (24.0, 308.0, 296.0, 401.0),
        content: (82.78, 78.0, 237.22, 182.0),
      ),
      (
        title: (24.0, 214.0, 296.0, 296.0),
        description: (24.0, 308.0, 296.0, 401.0),
        content: (24.0, 78.0, 296.0, 182.0),
      ),
    ],
  ),
  (
    size: Size(320, 640),
    language: 'th',
    scale: 1.5,
    art: (24.0, 82.0, 296.0, 218.2),
    steps: [
      (
        title: (24.0, 250.2, 296.0, 344.2),
        description: (24.0, 356.2, 296.0, 500.2),
        content: (91.9, 82.0, 228.1, 218.2),
      ),
      (
        title: (24.0, 250.2, 296.0, 344.2),
        description: (24.0, 356.2, 296.0, 464.2),
        content: (58.87150000000001, 82.0, 261.1285, 218.2),
      ),
      (
        title: (24.0, 250.2, 296.0, 344.2),
        description: (24.0, 356.2, 296.0, 464.2),
        content: (24.0, 104.4182857142857, 296.0, 218.2),
      ),
    ],
  ),
  (
    size: Size(320, 740),
    language: 'en',
    scale: 2.0,
    art: null,
    steps: [
      (
        title: (24.0, 91.0, 296.0, 339.0),
        description: (24.0, 351.0, 296.0, 687.0),
        content: null,
      ),
      (
        title: (24.0, 91.0, 296.0, 277.0),
        description: (24.0, 289.0, 296.0, 529.0),
        content: null,
      ),
      (
        title: (24.0, 91.0, 296.0, 277.0),
        description: (24.0, 289.0, 296.0, 529.0),
        content: null,
      ),
    ],
  ),
];

/// The flow with motion allowed (the shared fixture turns animations off).
class _Flow {
  _Flow({this.reduceMotion = false, Locale locale = const Locale('en')})
      : language = ValueNotifier(locale);

  final bool reduceMotion;
  final ValueNotifier<Locale> language;
  int finished = 0;

  Widget app() => ValueListenableBuilder<Locale>(
        valueListenable: language,
        builder: (_, locale, __) => MaterialApp(
          theme: AppTheme.light,
          locale: locale,
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
          home: OnboardingFlow(
            onFinished: () => finished++,
            onLocaleChanged: (value) => language.value = value,
          ),
        ),
      );

  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.runAsync(loadOnboardingEnglishFonts);
    await tester.pumpWidget(app());
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    language.dispose();
  }
}

String _progressLabel(WidgetTester tester) =>
    tester.getSemantics(_progress).label;

void _expectEveryKeyOnce(WidgetTester tester, String label) {
  for (final key in _artKeys) {
    expect(_key(key).evaluate().length, lessThanOrEqualTo(1),
        reason: '$label: $key');
  }
  for (final channel in _channels) {
    expect(_logo(channel), findsOneWidget, reason: '$label: $channel');
  }
  expect(_content, findsOneWidget, reason: label);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('settled pictures', () {
    const sizes = [
      Size(300, 176),
      Size(300, 128),
      Size(300, 96),
      Size(300, 64),
      Size(272, 128),
      // Narrow slots where step 2 scales down to fit.
      Size(232, 176),
      Size(232, 128),
      Size(232, 64),
    ];

    for (final language in ['th', 'en']) {
      testWidgets('each step matches the picture main drew ($language)',
          (tester) async {
        for (final size in sizes) {
          for (var step = 0; step < 3; step++) {
            final label = '$language step ${step + 1} at $size';
            await tester.pumpWidget(_host(
                _LegacyStepArt(step: step, height: size.height),
                width: size.width,
                language: language));
            final legacyFrame = find.byType(_LegacyStepArt);
            final expected =
                _pictureRects(tester, legacyFrame, step: step, legacy: true);
            final expectedLooks =
                _pictureLooks(tester, legacyFrame, step: step, legacy: true);

            // The art frozen at that step and the live art at rest on it.
            for (final art in <Widget>[
              OnboardingStoryArt(
                  page: step.toDouble(),
                  height: size.height,
                  animate: false),
              OnboardingStoryArt(
                  key: ValueKey('story-$step-$size'),
                  page: step.toDouble(),
                  height: size.height),
            ]) {
              await tester.pumpWidget(
                  _host(art, width: size.width, language: language));
              final actual =
                  _pictureRects(tester, _story, step: step, legacy: false);
              expect(actual.keys.toSet(), expected.keys.toSet(),
                  reason: '$label (${art.key == null ? 'frozen' : 'live'})');
              for (final name in expected.keys) {
                expect(actual[name], _sameRect(expected[name]!),
                    reason: '$label (${art.key == null ? 'frozen' : 'live'}): $name');
              }
              expect(
                  _pictureLooks(tester, _story, step: step, legacy: false),
                  expectedLooks,
                  reason: '$label (${art.key == null ? 'frozen' : 'live'})');
              expect(_nothingRunning(), isTrue, reason: label);
            }
          }
        }
      });
    }

    testWidgets('the content box is the ground on steps 1-2 and the card on 3',
        (tester) async {
      for (final size in sizes) {
        for (var step = 0; step < 3; step++) {
          await tester.pumpWidget(_host(
              OnboardingStoryArt(
                  page: step.toDouble(), height: size.height, animate: false),
              width: size.width));
          final content = tester.getRect(_content);
          expect(content, _sameRect(tester.getRect(step < 2 ? _ground : _card)),
              reason: 'step ${step + 1} at $size');
          expect(content.bottom, closeTo(tester.getRect(_story).bottom, 1e-6),
              reason: 'step ${step + 1} at $size');
        }
      }
    });

    test('layout functions keep the step pictures inside their slot', () {
      for (final size in sizes) {
        final slot = Offset.zero & size;
        for (var step = 0; step < 3; step++) {
          final layout = switch (step) {
            0 => OnboardingArtLayout.gathered(size),
            1 => OnboardingArtLayout.clipWithChannels(size),
            _ => OnboardingArtLayout.plannedWeek(size),
          };
          final parts = [
            layout.content,
            ...layout.logos,
            if (layout.ground != null) layout.ground!,
            if (layout.clip != null) layout.clip!,
            if (layout.week != null) ...[
              layout.week!.card,
              ...layout.week!.cells,
              ...layout.week!.labels,
            ],
          ];
          for (final part in parts) {
            expect(slot.inflate(1e-6).contains(part.topLeft), isTrue);
            expect(slot.inflate(1e-6).contains(part.bottomRight), isTrue);
          }
          expect(layout.content.bottom, closeTo(size.height, 1e-9));
          expect(layout.logos, hasLength(4));
        }
      }
    });
  });

  group('in-between frames', () {
    testWidgets('0 -> 1: the ground widens around its centre with the logos',
        (tester) async {
      // Slots where step 2 keeps step 1's height: the logos stay at the same
      // distance from the ground's right, top and bottom edges.
      for (final size in const [
        Size(300, 176),
        Size(300, 96),
        Size(300, 64),
        Size(272, 128),
      ]) {
        Map<SocialPlatform, Rect> logos() => {
              for (final channel in _channels)
                channel: tester.getRect(_logo(channel)),
            };
        await _pumpStory(tester,
            page: 0, settled: false, width: size.width, height: size.height);
        final square = tester.getRect(_ground);
        final start = logos();
        await _pumpStory(tester,
            page: 1, settled: false, width: size.width, height: size.height);
        final wide = tester.getRect(_ground);
        for (final page in [0.25, 0.5, 0.75]) {
          final label = 'p=$page at $size';
          await _pumpStory(tester,
              page: page,
              settled: false,
              width: size.width,
              height: size.height);
          final ground = tester.getRect(_ground);
          expect(ground.width, greaterThan(square.width + .5), reason: label);
          expect(ground.width, lessThan(wide.width - .5), reason: label);
          expect(ground.center.dx, closeTo(square.center.dx, 1e-6),
              reason: label);
          expect(ground.top, closeTo(square.top, 1e-6), reason: label);
          expect(ground.bottom, closeTo(square.bottom, 1e-6), reason: label);
          for (final channel in _channels) {
            final logo = tester.getRect(_logo(channel));
            final first = start[channel]!;
            expect(logo.size, _sameSize(first.size),
                reason: '$label: $channel');
            expect(ground.right - logo.right,
                closeTo(square.right - first.right, 1e-6),
                reason: '$label: $channel');
            expect(logo.top - ground.top, closeTo(first.top - square.top, 1e-6),
                reason: '$label: $channel');
            expect(ground.bottom - logo.bottom,
                closeTo(square.bottom - first.bottom, 1e-6),
                reason: '$label: $channel');
          }
          // The grid box still bounds the four logos in reading order.
          final grid = tester.getRect(_grid);
          final tiktok = tester.getRect(_logo(SocialPlatform.tiktok));
          final facebook = tester.getRect(_logo(SocialPlatform.facebookReels));
          expect(grid, _sameRect(Rect.fromPoints(tiktok.topLeft, facebook.bottomRight)),
              reason: label);
        }
        expect(_nothingRunning(), isTrue);
      }
    });

    testWidgets('0 -> 1 on a narrow slot keeps the logos locked to the ground',
        (tester) async {
      const size = Size(232, 176);
      Rect logo(SocialPlatform channel) => tester.getRect(_logo(channel));
      await _pumpStory(tester, page: 0, settled: false, width: 232);
      final g0 = tester.getRect(_ground);
      final l0 = logo(SocialPlatform.facebookReels);
      await _pumpStory(tester, page: 1, settled: false, width: 232);
      final g1 = tester.getRect(_ground);
      final l1 = logo(SocialPlatform.facebookReels);
      expect(g1.height, lessThan(g0.height), reason: 'step 2 scales down');
      await _pumpStory(tester, page: .5, settled: false, width: size.width);
      final g = tester.getRect(_ground);
      final l = logo(SocialPlatform.facebookReels);
      expect(g.right - l.right,
          closeTo(((g0.right - l0.right) + (g1.right - l1.right)) / 2, 1e-6));
      expect(l.top - g.top,
          closeTo(((l0.top - g0.top) + (l1.top - g1.top)) / 2, 1e-6));
      expect(l.width, closeTo((l0.width + l1.width) / 2, 1e-6));
    });

    testWidgets('0 -> 1: the clip slides in over the second half',
        (tester) async {
      for (final width in [300.0, 232.0]) {
        await _pumpStory(tester, page: 1, settled: false, width: width);
        final resting = tester.getRect(_clip);
        final frame = tester.getRect(_story);
        for (final page in [0.1, 0.25, 0.5]) {
          await _pumpStory(tester, page: page, settled: false, width: width);
          expect(_clip, findsNothing, reason: 'p=$page');
        }
        double? lastLeft;
        double? lastOpacity;
        for (final page in [0.6, 0.75, 0.9]) {
          await _pumpStory(tester, page: page, settled: false, width: width);
          final rect = tester.getRect(_clip);
          final opacity = _fade(tester, _clip);
          expect(opacity, inExclusiveRange(0, 1), reason: 'p=$page');
          expect(rect.left, lessThan(resting.left), reason: 'p=$page');
          expect(resting.left - rect.left, lessThanOrEqualTo(20 + 1e-6));
          expect(rect.left, greaterThanOrEqualTo(frame.left - 1e-6),
              reason: 'the clip never leaves the slot');
          expect(rect.size, _sameSize(resting.size));
          if (lastLeft != null) expect(rect.left, greaterThan(lastLeft));
          if (lastOpacity != null) expect(opacity, greaterThan(lastOpacity));
          lastLeft = rect.left;
          lastOpacity = opacity;
        }
      }
    });

    testWidgets('1 -> 2: each logo flies straight to its day cell and shrinks',
        (tester) async {
      for (final size in const [
        Size(300, 176),
        Size(300, 96),
        Size(300, 64),
        Size(232, 176),
        Size(272, 128),
      ]) {
        await _pumpStory(tester,
            page: 1, settled: false, width: size.width, height: size.height);
        final from = {
          for (final channel in _channels)
            channel: tester.getRect(_logo(channel)),
        };
        await _pumpStory(tester,
            page: 2, settled: false, width: size.width, height: size.height);
        final to = {
          for (final channel in _channels)
            channel: tester.getRect(_logo(channel)),
        };
        final lastDistance = <SocialPlatform, double>{};
        final lastSize = <SocialPlatform, double>{};
        for (var i = 0; i <= 20; i++) {
          final page = 1 + i / 20;
          await _pumpStory(tester,
              page: page,
              settled: false,
              width: size.width,
              height: size.height);
          for (final channel in _channels) {
            final label = 'p=$page at $size: $channel';
            final rect = tester.getRect(_logo(channel));
            final start = from[channel]!;
            final end = to[channel]!;
            expect(end.width, lessThan(start.width), reason: label);
            final distance = (rect.center - end.center).distance;
            if (lastDistance[channel] != null) {
              expect(distance, lessThanOrEqualTo(lastDistance[channel]! + 1e-9),
                  reason: label);
              expect(rect.width, lessThanOrEqualTo(lastSize[channel]! + 1e-9),
                  reason: label);
            }
            lastDistance[channel] = distance;
            lastSize[channel] = rect.width;
            // On the straight line from the grid slot to the cell.
            final path = end.center - start.center;
            final travelled = rect.center - start.center;
            final cross = path.dx * travelled.dy - path.dy * travelled.dx;
            expect(cross.abs() / math.max(path.distance, 1), lessThan(1e-6),
                reason: label);
          }
        }
        // Reading order: TikTok leaves first.
        await _pumpStory(tester,
            page: 1.08, settled: false, width: size.width, height: size.height);
        final moved = [
          for (final channel in _channels)
            (tester.getRect(_logo(channel)).center - from[channel]!.center)
                .distance,
        ];
        expect(moved.first, greaterThan(0));
        expect(moved.last, 0);
      }
    });

    testWidgets('1 -> 2: clip and ground fade out, the card fades in and rises',
        (tester) async {
      await _pumpStory(tester, page: 1, settled: false);
      final clip = tester.getRect(_clip);
      await _pumpStory(tester, page: 2, settled: false);
      final card = tester.getRect(_card);

      await _pumpStory(tester, page: 1.15, settled: false);
      expect(_fade(tester, _clip), inExclusiveRange(0, 1));
      final scale = _paintedScale(tester, _clip);
      expect(scale, inExclusiveRange(.9, 1));
      expect(tester.getRect(_clip).center.dx, closeTo(clip.center.dx, 1e-6));
      expect(_fade(tester, _ground), inExclusiveRange(0, 1));
      expect(_card, findsNothing);

      await _pumpStory(tester, page: 1.4, settled: false);
      expect(_clip, findsNothing, reason: 'gone after the first third');
      expect(_fade(tester, _ground), inExclusiveRange(0, 1));
      expect(_fade(tester, _card), inExclusiveRange(0, 1));
      final rising = tester.getRect(_card);
      expect(rising.top - card.top, inExclusiveRange(0, 8 + 1e-6));

      await _pumpStory(tester, page: 1.6, settled: false);
      expect(_ground, findsNothing, reason: 'gone after the first half');

      // The content box blends from the ground to the card.
      await _pumpStory(tester, page: 1.5, settled: false);
      expect(_content, findsOneWidget);
      expect(tester.getRect(_content).bottom,
          closeTo(tester.getRect(_story).bottom, 1e-6));
    });

    testWidgets('parts coming and going never rebuild the logos',
        (tester) async {
      await _pumpStory(tester, page: 0, settled: false);
      final logos = [
        for (final channel in _channels) tester.element(_logo(channel)),
      ];
      // The clip arrives, the grid box goes, the card arrives, the clip and
      // the ground go: the same four logo elements stay.
      for (final page in [0.4, 0.6, 1.0, 1.1, 1.3, 1.6, 2.0, 1.0, 0.0]) {
        await _pumpStory(tester, page: page, settled: false);
        for (var i = 0; i < _channels.length; i++) {
          expect(tester.element(_logo(_channels[i])), same(logos[i]),
              reason: 'p=$page: ${_channels[i]}');
        }
      }
    });

    testWidgets('with reduced motion a dragged page shows settled pictures only',
        (tester) async {
      for (final (page, step) in const [(0.3, 0), (0.6, 1), (1.4, 1), (1.7, 2)]) {
        await _pumpStory(tester,
            page: page, settled: false, reduceMotion: true);
        final shown = _pictureRects(tester, _story, step: step, legacy: false);
        await tester.pumpWidget(_host(
            OnboardingStoryArt(
                key: const ValueKey('settled'),
                page: step.toDouble(),
                height: 176,
                animate: false),
            width: 300));
        final settled =
            _pictureRects(tester, _story, step: step, legacy: false);
        expect(shown.keys.toSet(), settled.keys.toSet(), reason: 'p=$page');
        for (final name in settled.keys) {
          expect(shown[name], _sameRect(settled[name]!),
              reason: 'p=$page: $name');
        }
      }
    });
  });

  group('beats', () {
    testWidgets('the first appearance fades the ground in, then pops the logos',
        (tester) async {
      await _pumpStory(tester, page: 0, intro: true);
      expect(_fade(tester, _ground), 0);
      expect(_paintedScale(tester, _ground), closeTo(.94, 1e-6));
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 0);
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(_fade(tester, _ground), inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_fade(tester, _ground), 1);
      expect(_fade(tester, _logo(SocialPlatform.tiktok)), 0);
      await tester.pump(const Duration(milliseconds: 50));
      // 250 ms: TikTok is popping, Facebook (third after it) waits.
      expect(_fade(tester, _logo(SocialPlatform.tiktok)), inExclusiveRange(0, 1));
      expect(_paintedScale(tester, _logo(SocialPlatform.tiktok)),
          inExclusiveRange(.6, 1.2));
      expect(_fade(tester, _logo(SocialPlatform.facebookReels)), 0);
      expect(
          _paintedScale(tester, _logo(SocialPlatform.facebookReels)),
          closeTo(.6, 1e-6));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_fade(tester, _logo(SocialPlatform.youtubeShorts)),
          greaterThan(0));
      expect(_fade(tester, _logo(SocialPlatform.instagramReels)), 0);
      await tester.pumpAndSettle();
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 1);
        expect(_paintedScale(tester, _logo(channel)), 1);
      }
      expect(_paintedScale(tester, _ground), 1);
      expect(_nothingRunning(), isTrue);
    });

    testWidgets('without the intro flag the art appears settled',
        (tester) async {
      await _pumpStory(tester, page: 0);
      expect(_nothingRunning(), isTrue);
      expect(_fade(tester, _ground), 1);
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 1);
      }
    });

    testWidgets('arriving on step 2 plays the clip, then rests at 40%',
        (tester) async {
      await _pumpStory(tester, page: 0);
      await _pumpStory(tester, page: .8, settled: false);
      // On the way the play mark waits and the scrubber is empty.
      expect(_playOpacity(tester), 0);
      expect(_played(tester), 0);
      await _pumpStory(tester, page: 1, settled: false);
      expect(_nothingRunning(), isTrue, reason: 'waits for the page to settle');
      await _pumpStory(tester, page: 1, settled: true);
      expect(_nothingRunning(), isFalse);
      expect(_playOpacity(tester), 0);
      await tester.pump(const Duration(milliseconds: 60));
      expect(_playOpacity(tester), inExclusiveRange(0, 1));
      expect(_paintedScale(tester, _play), inExclusiveRange(.6, 1.2));
      final peak = <SocialPlatform, double>{
        for (final channel in _channels) channel: 1,
      };
      var lastPlayed = _played(tester);
      final pulsedAt = <SocialPlatform, double>{};
      for (var ms = 60; ms < 1000; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        final played = _played(tester);
        expect(played, greaterThanOrEqualTo(lastPlayed - 1e-9), reason: '$ms ms');
        lastPlayed = played;
        for (final channel in _channels) {
          final scale = _paintedScale(tester, _logo(channel));
          if (scale > 1.001) pulsedAt.putIfAbsent(channel, () => played);
          peak[channel] = math.max(peak[channel]!, scale);
        }
      }
      expect(_playOpacity(tester), 1);
      // Each logo answers in reading order as the fill passes it.
      final order = [for (final channel in _channels) pulsedAt[channel]];
      expect(order.whereType<double>(), hasLength(3),
          reason: 'Facebook pulses when the fill completes');
      expect(order[0]!, closeTo(.25, .06));
      expect(order[1]!, closeTo(.5, .06));
      expect(order[2]!, closeTo(.75, .06));
      for (var ms = 0; ms < 100; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        for (final channel in _channels) {
          peak[channel] =
              math.max(peak[channel]!, _paintedScale(tester, _logo(channel)));
        }
      }
      expect(_played(tester), 1, reason: 'a short hold when full');
      for (var ms = 0; ms < 300; ms += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        for (final channel in _channels) {
          peak[channel] =
              math.max(peak[channel]!, _paintedScale(tester, _logo(channel)));
        }
      }
      for (final channel in _channels) {
        expect(peak[channel]!, inInclusiveRange(1.08, 1.12), reason: '$channel');
      }
      // Then the scrubber eases back to its resting 40%.
      expect(_played(tester), inExclusiveRange(.4, 1));
      await tester.pumpAndSettle();
      expect(_played(tester), closeTo(.4, 1e-9));
      expect(_playOpacity(tester), 1);
      expect(_paintedScale(tester, _play), 1);
      for (final channel in _channels) {
        expect(_paintedScale(tester, _logo(channel)), 1);
      }
      expect(_nothingRunning(), isTrue);
    });

    testWidgets('coming back to step 2 from step 3 plays nothing',
        (tester) async {
      await _pumpStory(tester, page: 2);
      for (final page in [1.8, 1.5, 1.2, 1.0]) {
        await _pumpStory(tester, page: page, settled: false);
        if (_clip.evaluate().isNotEmpty) {
          expect(_playOpacity(tester), 1, reason: 'p=$page');
          expect(_played(tester), closeTo(.4, 1e-9), reason: 'p=$page');
        }
      }
      await _pumpStory(tester, page: 1, settled: true);
      expect(_nothingRunning(), isTrue);
      expect(_playOpacity(tester), 1);
      expect(_played(tester), closeTo(.4, 1e-9));
    });

    testWidgets('step 3 marks wait for the page, then tint, pop and fade in',
        (tester) async {
      await _pumpStory(tester, page: 1);
      for (final page in [1.4, 1.8, 2.0]) {
        await _pumpStory(tester, page: page, settled: false);
        expect(_done, findsNothing, reason: 'p=$page');
        expect(_waiting, findsNothing, reason: 'p=$page');
        expect(_wednesday(tester), AppTheme.glassDeep, reason: 'p=$page');
      }
      await _pumpStory(tester, page: 2, settled: true);
      expect(_nothingRunning(), isFalse);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_fade(tester, _done), inExclusiveRange(0, 1));
      expect(_paintedScale(tester, _done), inExclusiveRange(.6, 1.2));
      expect(_wednesday(tester), isNot(AppTheme.glassDeep));
      expect(_wednesday(tester), isNot(AppTheme.mint));
      expect(_waiting, findsNothing, reason: 'the clock follows the check');
      await tester.pump(const Duration(milliseconds: 100));
      expect(_fade(tester, _waiting), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(_fade(tester, _done), 1);
      expect(_paintedScale(tester, _done), 1);
      expect(_fade(tester, _waiting), 1);
      expect(_wednesday(tester), AppTheme.mint);
      expect(_nothingRunning(), isTrue);

      // Leaving step 3 hides the marks at once; going back plays no beat.
      await _pumpStory(tester, page: 1.99, settled: false);
      expect(_done, findsNothing);
      expect(_waiting, findsNothing);
      expect(_wednesday(tester), AppTheme.glassDeep);
      expect(_nothingRunning(), isTrue);
      // A drag that returns to step 3 shows the marks again with the beat.
      await _pumpStory(tester, page: 2, settled: true);
      expect(_nothingRunning(), isFalse);
      await tester.pumpAndSettle();
      expect(_fade(tester, _done), 1);
      expect(_fade(tester, _waiting), 1);
    });

    testWidgets('resting on step 3 without motion shows the marks',
        (tester) async {
      await _pumpStory(tester, page: 2);
      expect(_nothingRunning(), isTrue);
      expect(_fade(tester, _done), 1);
      expect(_fade(tester, _waiting), 1);
      expect(_wednesday(tester), AppTheme.mint);
    });

    testWidgets('leaving mid-beat stops it and restores the resting parts',
        (tester) async {
      // Intro.
      await _pumpStory(tester, page: 0, intro: true, key: const ValueKey(1));
      await tester.pump(const Duration(milliseconds: 120));
      expect(_nothingRunning(), isFalse);
      await _pumpStory(tester, page: .1, settled: false, key: const ValueKey(1));
      expect(_nothingRunning(), isTrue);
      expect(_fade(tester, _ground), 1);
      expect(_paintedScale(tester, _ground), 1);
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 1);
        expect(_paintedScale(tester, _logo(channel)), 1);
      }
      // Returning to step 1 does not replay the first appearance.
      await _pumpStory(tester, page: 0, key: const ValueKey(1));
      expect(_nothingRunning(), isTrue);

      // Clip beat.
      await _pumpStory(tester, page: .7, settled: false, key: const ValueKey(1));
      await _pumpStory(tester, page: 1, key: const ValueKey(1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_nothingRunning(), isFalse);
      expect(_played(tester), inExclusiveRange(0, 1));
      await _pumpStory(tester, page: .95, settled: false, key: const ValueKey(1));
      expect(_nothingRunning(), isTrue);
      expect(_playOpacity(tester), 1);
      expect(_paintedScale(tester, _play), 1);
      expect(_played(tester), closeTo(.4, 1e-9));
      for (final channel in _channels) {
        expect(_paintedScale(tester, _logo(channel)), 1);
      }
      await _pumpStory(tester, page: 1, key: const ValueKey(1));
      expect(_nothingRunning(), isTrue, reason: 'not a forward arrival');

      // Week beat.
      await _pumpStory(tester, page: 1.5, settled: false, key: const ValueKey(1));
      await _pumpStory(tester, page: 2, key: const ValueKey(1));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_nothingRunning(), isFalse);
      await _pumpStory(tester, page: 1.9, settled: false, key: const ValueKey(1));
      expect(_nothingRunning(), isTrue);
      expect(_done, findsNothing);
      expect(_waiting, findsNothing);

      // Unmounting mid-beat leaves nothing behind.
      await _pumpStory(tester, page: 2, key: const ValueKey(1));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_nothingRunning(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(_nothingRunning(), isTrue);
    });

    testWidgets('with animations disabled nothing ever schedules a frame',
        (tester) async {
      for (final (page, settled) in const [
        (0.0, true),
        (0.4, false),
        (0.8, false),
        (1.0, true),
        (1.5, false),
        (2.0, true),
        (1.0, true),
        (0.0, true),
      ]) {
        await _pumpStory(tester,
            page: page, settled: settled, intro: true, reduceMotion: true);
        // The app's own first frame may ask for one more; the art never does.
        await tester.pump();
        final label = 'p=$page';
        expect(tester.binding.hasScheduledFrame, isFalse, reason: label);
        expect(_nothingRunning(), isTrue, reason: label);
        for (final channel in _channels) {
          expect(_fade(tester, _logo(channel)), 1, reason: label);
          expect(_paintedScale(tester, _logo(channel)), 1, reason: label);
        }
        if (_ground.evaluate().isNotEmpty) {
          expect(_fade(tester, _ground), 1, reason: label);
        }
        if (_clip.evaluate().isNotEmpty) {
          expect(_fade(tester, _clip), 1, reason: label);
          expect(_playOpacity(tester), 1, reason: label);
          expect(_played(tester), closeTo(.4, 1e-9), reason: label);
        }
        if (_card.evaluate().isNotEmpty) {
          expect(_fade(tester, _done), 1, reason: label);
          expect(_fade(tester, _waiting), 1, reason: label);
          expect(_wednesday(tester), AppTheme.mint, reason: label);
        }
      }
    });

    testWidgets('the art adds nothing to the semantics tree', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final channelLabel = RegExp('TikTok|YouTube|Instagram|Facebook|logo',
            caseSensitive: false);
        for (final page in [0.0, 0.5, 1.0, 1.5, 2.0]) {
          await _pumpStory(tester, page: page, settled: false);
          expect(find.bySemanticsLabel(channelLabel), findsNothing,
              reason: 'p=$page');
          expect(find.bySemanticsLabel(RegExp('^[A-Z]\$')), findsNothing,
              reason: 'p=$page');
        }
      } finally {
        semantics.dispose();
      }
    });
  });

  group('in the flow', () {
    testWidgets('text and art stay exactly where main put them',
        (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final layout in _mainLayouts) {
        tester.view.physicalSize = layout.size;
        tester.view.devicePixelRatio = 1;
        final fixture = OnboardingEnglishFixture(
            locale: Locale(layout.language), scale: layout.scale);
        await fixture.mount(tester);
        final titles = layout.language == 'th'
            ? onboardingThaiTitles
            : onboardingEnglishTitles;
        final descriptions = layout.language == 'th'
            ? onboardingThaiDescriptions
            : onboardingEnglishDescriptions;
        for (var step = 0; step < 3; step++) {
          final label = '${layout.size} ${layout.language} '
              '${layout.scale}x step ${step + 1}';
          final expected = layout.steps[step];
          expect(_textSlot(tester, find.text(titles[step])),
              _sameRect(_rect(expected.title), .01),
              reason: '$label title');
          expect(_textSlot(tester, find.text(descriptions[step])),
              _sameRect(_rect(expected.description), .01),
              reason: '$label description');
          final art = layout.art;
          if (art == null) {
            expect(_story, findsNothing, reason: label);
            for (final key in _artKeys) {
              expect(_key(key), findsNothing, reason: '$label: $key');
            }
          } else {
            expect(tester.getRect(_story), _sameRect(_rect(art), .01),
                reason: '$label art');
            expect(tester.getRect(_content),
                _sameRect(_rect(expected.content!), .01),
                reason: '$label content');
          }
          if (step < 2) await nextOnboardingEnglish(tester);
        }
        await fixture.close(tester);
      }
    });

    testWidgets('the art is mounted once above the pages', (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      expect(_story, findsOneWidget);
      // Each page keeps an empty box of the art's height where it used to be.
      expect(
          find.descendant(
              of: find.byType(PageView), matching: _story),
          findsNothing);
      final art = tester.getRect(_story);
      final title = tester.getRect(find.text(onboardingEnglishTitles[0]));
      expect(title.top - art.bottom, closeTo(32, .01));
      await flow.close(tester);
    });

    testWidgets('Next animates the art through in-between frames',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      final square = tester.getRect(_ground);
      await tester.tap(_next);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final moving = tester.getRect(_ground);
      expect(moving.width, greaterThan(square.width + 1));
      await tester.pumpAndSettle();
      final wide = tester.getRect(_ground);
      expect(moving.width, lessThan(wide.width - 1));
      final logos = {
        for (final channel in _channels) channel: tester.getRect(_logo(channel)),
      };

      await tester.tap(_next);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      for (final channel in _channels) {
        expect(tester.getRect(_logo(channel)), isNot(logos[channel]),
            reason: '$channel');
      }
      await tester.pumpAndSettle();
      final settled = {
        for (final channel in _channels) channel: tester.getRect(_logo(channel)),
      };
      await tester.tap(_back);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      for (final channel in _channels) {
        final rect = tester.getRect(_logo(channel));
        expect(rect, isNot(settled[channel]), reason: '$channel');
        expect(rect, isNot(logos[channel]), reason: '$channel');
      }
      await tester.pumpAndSettle();
      for (final channel in _channels) {
        expect(tester.getRect(_logo(channel)), _sameRect(logos[channel]!, .01));
      }
      expect(flow.finished, 0);
      await flow.close(tester);
    });

    testWidgets('a horizontal drag moves the art with the finger',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      final square = tester.getRect(_ground).width;
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(PageView)));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      var last = tester.getRect(_ground).width;
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(-40, 0));
        await tester.pump();
        final width = tester.getRect(_ground).width;
        expect(width, greaterThan(last), reason: 'move ${i + 1}');
        last = width;
      }
      expect(last, greaterThan(square + 1));
      // Drag back: the picture follows the finger home.
      await gesture.moveBy(const Offset(400, 0));
      await tester.pump();
      expect(tester.getRect(_ground).width, closeTo(square, .01));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_progressLabel(tester), 'Step 1 of 3');
      expect(tester.getRect(_ground).width, closeTo(square, .01));
      await flow.close(tester);
    });

    testWidgets('the art never blocks a tap or a swipe', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final flow = _Flow();
        await flow.mount(tester);
        expect(
            tester
                .widget<IgnorePointer>(find
                    .ancestor(of: _story, matching: find.byType(IgnorePointer))
                    .first)
                .ignoring,
            isTrue);
        expect(
            find.bySemanticsLabel(RegExp('TikTok|YouTube|Instagram|Facebook',
                caseSensitive: false)),
            findsOneWidget,
            reason: 'only the step 1 description names the channels');
        await tester.flingFrom(
            tester.getCenter(_story), const Offset(-300, 0), 1200);
        await tester.pumpAndSettle();
        expect(_progressLabel(tester), 'Step 2 of 3');
        await tester.flingFrom(
            tester.getCenter(_story), const Offset(300, 0), 1200);
        await tester.pumpAndSettle();
        expect(_progressLabel(tester), 'Step 1 of 3');
        expect(flow.finished, 0);
        await flow.close(tester);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('skip, back, dots, language and system back work as before',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final platformCalls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform, (call) async {
        platformCalls.add(call.method);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      try {
        final flow = _Flow();
        await flow.mount(tester);
        final state = tester.state(find.byType(OnboardingFlow));
        await tester.tap(_next);
        await tester.pumpAndSettle();
        expect(_progressLabel(tester), 'Step 2 of 3');
        await tester.tap(_key('onboarding-language'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ไทย'));
        await tester.pumpAndSettle();
        expect(find.text(onboardingThaiTitles[1]), findsOneWidget);
        expect(tester.state(find.byType(OnboardingFlow)), same(state));
        expect(_progressLabel(tester), 'ขั้นตอนที่ 2 จาก 3');
        await tester.tap(_back);
        await tester.pumpAndSettle();
        expect(find.text(onboardingThaiTitles[0]), findsOneWidget);
        expect(_back, findsNothing);
        await tester.tap(_next);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(onboardingThaiTitles[0]), findsOneWidget);
        expect(platformCalls, isNot(contains('SystemNavigator.pop')));
        await tester.tap(_next);
        await tester.pumpAndSettle();
        await tester.tap(_next);
        await tester.pumpAndSettle();
        expect(find.text(onboardingThaiTitles[2]), findsOneWidget);
        await tester.tap(_key('onboarding-skip'));
        await tester.pumpAndSettle();
        expect(flow.finished, 1);
        await flow.close(tester);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('the first appearance plays once per flow mount',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester, settle: false);
      expect(_fade(tester, _ground), 0);
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 0);
      }
      await tester.pumpAndSettle();
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 1);
      }
      await tester.tap(_next);
      await tester.pumpAndSettle();
      await tester.tap(_back);
      for (var ms = 0; ms < 1500; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_fade(tester, _ground), 1, reason: '$ms ms');
        expect(_paintedScale(tester, _ground), 1, reason: '$ms ms');
        for (final channel in _channels) {
          expect(_fade(tester, _logo(channel)), 1, reason: '$ms ms');
        }
      }
      // A language change keeps the same art; the intro does not replay.
      flow.language.value = const Locale('th');
      await tester.pump();
      expect(_fade(tester, _ground), 1);
      await tester.pumpAndSettle();
      await flow.close(tester);
    });

    testWidgets('the step 2 beat plays after Next, not after Back',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      await tester.tap(_next);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(_playOpacity(tester), 0, reason: 'waits during the page move');
      expect(_played(tester), 0);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_played(tester), inExclusiveRange(.4, 1));
      expect(_playOpacity(tester), 1);
      await tester.pumpAndSettle();
      expect(_played(tester), closeTo(.4, 1e-9));

      await tester.tap(_next);
      await tester.pumpAndSettle();
      await tester.tap(_back);
      await tester.pump();
      for (var ms = 0; ms < 2000; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (_clip.evaluate().isEmpty) continue;
        expect(_playOpacity(tester), 1, reason: '$ms ms');
        expect(_played(tester), closeTo(.4, 1e-9), reason: '$ms ms');
        for (final channel in _channels) {
          expect(_paintedScale(tester, _logo(channel)), 1,
              reason: '$ms ms: $channel');
        }
      }
      expect(_progressLabel(tester), 'Step 2 of 3');
      await flow.close(tester);
    });

    testWidgets('step 3 marks stay hidden until the page settles',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      await tester.tap(_next);
      await tester.pumpAndSettle();
      await tester.tap(_next);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(_card, findsOneWidget);
      expect(_done, findsNothing);
      expect(_waiting, findsNothing);
      expect(_wednesday(tester), AppTheme.glassDeep);
      await tester.pumpAndSettle();
      expect(_fade(tester, _done), 1);
      expect(_fade(tester, _waiting), 1);
      expect(_wednesday(tester), AppTheme.mint);
      // Starting to leave hides them at once.
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(PageView)));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(_done, findsNothing);
      expect(_waiting, findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_progressLabel(tester), 'Step 3 of 3');
      expect(_fade(tester, _done), 1);
      expect(_fade(tester, _waiting), 1);
      await flow.close(tester);
    });

    testWidgets('every art key stays on one element through the transitions',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      for (final control in [_next, _next, _back, _back]) {
        await tester.tap(control);
        await tester.pump();
        for (var ms = 0; ms < 400; ms += 20) {
          await tester.pump(const Duration(milliseconds: 20));
          _expectEveryKeyOnce(tester, '$control +$ms ms');
        }
        await tester.pumpAndSettle();
        _expectEveryKeyOnce(tester, '$control settled');
      }
      await flow.close(tester);
    });

    testWidgets('with animations disabled the flow schedules nothing',
        (tester) async {
      final flow = _Flow(reduceMotion: true);
      await flow.mount(tester, settle: false);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_nothingRunning(), isTrue);
      for (final channel in _channels) {
        expect(_fade(tester, _logo(channel)), 1);
      }
      final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
      for (final step in [1, 2, 1, 0, 2]) {
        pages.jumpToPage(step);
        await tester.pump();
        await tester.pump();
        final label = 'step ${step + 1}';
        expect(tester.binding.hasScheduledFrame, isFalse, reason: label);
        expect(_nothingRunning(), isTrue, reason: label);
        if (step == 1) {
          expect(_playOpacity(tester), 1, reason: label);
          expect(_played(tester), closeTo(.4, 1e-9), reason: label);
        }
        if (step == 2) {
          expect(_fade(tester, _done), 1, reason: label);
          expect(_fade(tester, _waiting), 1, reason: label);
          expect(_wednesday(tester), AppTheme.mint, reason: label);
        }
      }
      await flow.close(tester);
    });

    testWidgets('the art stays glued to the title when the page moves',
        (tester) async {
      final flow = _Flow();
      await flow.mount(tester);
      final title = find.text(onboardingEnglishTitles[0]);
      final gap = tester.getRect(title).top - tester.getRect(_content).bottom;
      final restTitle = tester.getRect(title).top;
      final position = tester
          .state<ScrollableState>(find.descendant(
              of: _key('onboarding-content'),
              matching: find.byType(Scrollable)))
          .position;
      // An overscroll pulls the page content down by 12 px.
      position.jumpTo(-12);
      await tester.pump();
      expect(tester.getRect(title).top, closeTo(restTitle + 12, .01));
      expect(tester.getRect(title).top - tester.getRect(_content).bottom,
          closeTo(gap, .01));
      await tester.pumpAndSettle();
      expect(tester.getRect(title).top, closeTo(restTitle, .01));
      expect(tester.getRect(title).top - tester.getRect(_content).bottom,
          closeTo(gap, .01));
      await flow.close(tester);
    });
  });
}

// ---------------------------------------------------------------------------
// The three per-step pictures exactly as main drew them (b71c24b4), kept as
// the reference the settled story pictures must match pixel for pixel.
// ---------------------------------------------------------------------------

const _legacyContentKey = ValueKey('onboarding-art-content');
const _legacyStroke = 1.0;
const _legacyLogoShare = 0.32;
const _legacyLogoGapShare = 0.08;
const _legacyGroundPadShare = (1 - 2 * _legacyLogoShare - _legacyLogoGapShare) / 2;

double _legacyRadiusFor(double edge) => edge >= 96
    ? AppTheme.radiusLg
    : (edge >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm);

class _LegacyStepArt extends StatelessWidget {
  const _LegacyStepArt({required this.step, required this.height});

  final int step;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: LayoutBuilder(builder: (context, constraints) {
          final size = Size(constraints.maxWidth, height);
          return switch (step.clamp(0, 2)) {
            0 => _LegacyGatheredChannels(size: size),
            1 => _LegacyClipWithChannels(size: size),
            _ => _LegacyPlannedWeek(size: size),
          };
        }),
      ),
    );
  }
}

Widget _legacyLogo(SocialPlatform platform, double size) {
  final drawn = size * (opticalLogoScale[platform] ?? 1);
  return SizedBox(
    key: ValueKey('onboarding-art-logo-${platform.apiValue}'),
    width: size,
    height: size,
    child: OverflowBox(
      minWidth: drawn,
      maxWidth: drawn,
      minHeight: drawn,
      maxHeight: drawn,
      child: SocialPlatformLogo(platform: platform, size: drawn, flat: true),
    ),
  );
}

Widget _legacyLogoGrid(double logo, double gap) {
  Widget row(int first) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _legacyLogo(_channels[first], logo),
          SizedBox(width: gap),
          _legacyLogo(_channels[first + 1], logo),
        ],
      );
  return Column(
    key: const ValueKey('onboarding-art-channel-grid'),
    mainAxisSize: MainAxisSize.min,
    children: [row(0), SizedBox(height: gap), row(2)],
  );
}

class _LegacyGatheredChannels extends StatelessWidget {
  const _LegacyGatheredChannels({required this.size});

  final Size size;

  @override
  Widget build(BuildContext context) {
    final side = math.min(size.height, size.width);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        key: _legacyContentKey,
        width: side,
        height: side,
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(_legacyRadiusFor(side)),
        ),
        alignment: Alignment.center,
        child: _legacyLogoGrid(
            side * _legacyLogoShare, side * _legacyLogoGapShare),
      ),
    );
  }
}

class _LegacyVideoClip extends StatelessWidget {
  const _LegacyVideoClip({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final width = height * 9 / 16;
    final ink = AppTheme.onDarkPrimary;
    final side = width * 0.14;
    Widget part(int flex, Color color) => Expanded(
          flex: flex,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            ),
          ),
        );
    return Container(
      key: const ValueKey('onboarding-art-clip'),
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.actionBackground,
        borderRadius: BorderRadius.circular(_legacyRadiusFor(width)),
      ),
      child: Stack(
        children: [
          Center(
            child: Icon(
              Icons.play_arrow_rounded,
              key: const ValueKey('onboarding-art-clip-play'),
              size: width * 0.34,
              color: ink,
            ),
          ),
          Positioned(
            key: const ValueKey('onboarding-art-clip-scrubber'),
            left: side,
            right: side,
            bottom: height * 0.08,
            height: math.max(2.0, width * 0.035),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                part(2, ink),
                part(3, ink.withValues(alpha: 0.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegacyClipWithChannels extends StatelessWidget {
  const _LegacyClipWithChannels({required this.size});

  final Size size;

  @override
  Widget build(BuildContext context) {
    final h = size.height;
    final grid0 = h * (2 * _legacyLogoShare + _legacyLogoGapShare);
    final width0 = h * (2 * _legacyGroundPadShare + _legacyLogoGapShare) +
        grid0 * 9 / 16 +
        grid0;
    final scale = math.min(1.0, size.width / width0);
    final height = h * scale;
    final pad = height * _legacyGroundPadShare;
    final gap = height * _legacyLogoGapShare;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        key: _legacyContentKey,
        height: height,
        padding: EdgeInsets.all(pad),
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(_legacyRadiusFor(height)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LegacyVideoClip(height: height - 2 * pad),
            SizedBox(width: gap),
            _legacyLogoGrid(height * _legacyLogoShare, gap),
          ],
        ),
      ),
    );
  }
}

class _LegacyPlannedWeek extends StatelessWidget {
  const _LegacyPlannedWeek({required this.size});

  final Size size;

  static const _postDays = [0, 2, 3, 5];
  static const _today = 2;

  static List<String> _weekdayInitials(BuildContext context) {
    final thai = onboardingUsesThai(context);
    final localeCode = Localizations.localeOf(context).languageCode;
    final sundayFirst = (thai && localeCode == 'th') ||
            localeCode == 'vi' ||
            localeCode == 'tl' ||
            localeCode == 'fil'
        ? MaterialLocalizations.of(context).narrowWeekdays
        : const DefaultMaterialLocalizations().narrowWeekdays;
    return [...sundayFirst.skip(1), sundayFirst.first];
  }

  @override
  Widget build(BuildContext context) {
    final initials = _weekdayInitials(context);
    final h = size.height;
    final padding = h >= 96 ? AppTheme.spaceMd : AppTheme.spaceSm;
    final w = size.width - 2 * padding - 2 * _legacyStroke;
    final cellGap = w * 0.014;
    final cellWidth = (w - 6 * cellGap) / 7;
    const labelSize = AppTheme.fontMicro;
    const labelHeight = labelSize * 1.4;
    final labelGap = h >= 96 ? AppTheme.spaceSm : AppTheme.spaceXs;
    final cellHeight = math.min(
        h - 2 * padding - 2 * _legacyStroke - labelHeight - labelGap,
        cellWidth * 2);
    final logo = math.min(cellWidth, cellHeight) * 0.7;
    final inset = math.min(cellWidth - logo, cellHeight - logo) / 2;
    final mark = cellWidth * 0.38;
    final showStatus = cellHeight >= inset + logo + inset * 0.6 + mark + inset;
    final radius = BorderRadius.circular(
        cellWidth >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm);
    final labelStyle = AppTheme.uiFont(
      fontSize: labelSize,
      color: AppTheme.textMuted,
    ).copyWith(height: 1.4);

    Widget? marker(int day) {
      final channel = _postDays.indexOf(day);
      if (channel < 0) return null;
      final (IconData, Color)? status = !showStatus
          ? null
          : channel == 0
              ? (Icons.check_circle_outline, AppTheme.statusDoneInk)
              : day == _today
                  ? (Icons.schedule, AppTheme.statusWaitingInk)
                  : null;
      return Padding(
        padding: EdgeInsets.only(top: inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _legacyLogo(_channels[channel], logo),
            if (status != null) ...[
              SizedBox(height: inset * 0.6),
              Icon(status.$1, size: mark, color: status.$2),
            ],
          ],
        ),
      );
    }

    return MediaQuery.withNoTextScaling(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          key: _legacyContentKey,
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.border, width: _legacyStroke),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  for (var day = 0; day < 7; day++) ...[
                    if (day > 0) SizedBox(width: cellGap),
                    SizedBox(
                      width: cellWidth,
                      height: labelHeight,
                      child: Text(initials[day],
                          key: ValueKey('onboarding-art-weekday-$day'),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          textAlign: TextAlign.center,
                          style: labelStyle),
                    ),
                  ],
                ],
              ),
              SizedBox(height: labelGap),
              Row(
                children: [
                  for (var day = 0; day < 7; day++) ...[
                    if (day > 0) SizedBox(width: cellGap),
                    Container(
                      key: ValueKey('onboarding-art-day-$day'),
                      width: cellWidth,
                      height: cellHeight,
                      alignment: Alignment.topCenter,
                      decoration: BoxDecoration(
                        color:
                            day == _today ? AppTheme.mint : AppTheme.glassDeep,
                        borderRadius: radius,
                      ),
                      child: marker(day),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
