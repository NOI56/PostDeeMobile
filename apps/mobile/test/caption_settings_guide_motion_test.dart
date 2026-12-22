import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/captions/caption_settings_guide_store.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/caption_settings_guide_layer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_caption_english_test.dart';
import 'uploader_video_english_test.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
Color get _scrim => AppTheme.sheetScrim;

Finder _key(String key) => find.byKey(ValueKey(key));
Finder get _barrier => _key('caption-settings-guide-barrier');
Finder get _button => _key('caption-settings-guide-button');
Finder get _rings => _key('caption-settings-guide-rings');

Finder get _bubbleFade => find
    .ancestor(
        of: _key('caption-settings-guide-bubble'),
        matching: find.byType(PostDeeFade))
    .first;

Color? _barrierColor(WidgetTester tester) =>
    tester.widget<ModalBarrier>(_barrier).color;

double _bubbleOpacity(WidgetTester tester) =>
    tester.widget<PostDeeFade>(_bubbleFade).opacity;

double _bubbleLift(WidgetTester tester) => tester
    .widget<Transform>(find
        .ancestor(of: _bubbleFade, matching: find.byType(Transform))
        .first)
    .transform
    .getTranslation()
    .y;

/// A real button with the guide over it, without the whole create-post screen.
class _Harness extends StatefulWidget {
  const _Harness(
      {required this.onOpen,
      this.reduceMotion = false,
      this.showTarget = true,
      this.showGuide = true});

  final VoidCallback onOpen;
  final bool reduceMotion;
  final bool showTarget;
  final bool showGuide;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final _link = LayerLink();
  final _target = GlobalKey();

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: widget.reduceMotion),
            child: child!),
        home: Scaffold(
          body: Stack(children: [
            Align(
              alignment: const Alignment(0.6, 0),
              child: widget.showTarget
                  ? CompositedTransformTarget(
                      link: _link,
                      child: KeyedSubtree(
                        key: _target,
                        child: IconButton(
                          key: const ValueKey('real-settings-button'),
                          onPressed: () {},
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (widget.showGuide)
              Positioned.fill(
                child: CaptionSettingsGuideLayer(
                  key: const ValueKey('caption-settings-guide'),
                  link: _link,
                  targetKey: _target,
                  title: 'Set up more caption options here',
                  message: 'Tap this button.',
                  buttonLabel: 'AI caption settings',
                  dismissLabel: 'Got it',
                  onOpenSettings: widget.onOpen,
                  onDismiss: () {},
                ),
              ),
          ]),
        ),
      );
}

/// Pumps single frames until the guide has measured the button and shows.
Future<void> _pumpUntilReady(WidgetTester tester) async {
  for (var i = 0; i < 120; i++) {
    if (_button.hitTestable().evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('the guide never became ready');
}

class _UnseenGuideStore implements CaptionSettingsGuideStore {
  @override
  Future<bool> hasSeen(String ownerUserId) async => false;

  @override
  Future<void> markSeen(String ownerUserId) async {}
}

class _MovingCaptionFixture extends CaptionEnglishFixture {
  _MovingCaptionFixture({super.dark});

  @override
  bool get reduceMotion => false;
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

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image =
        await layer.toImage(Offset.zero & view.size, pixelRatio: 2);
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

void main() {
  testWidgets(
      'the dim and explanation arrive together while the button takes the '
      'first tap', (tester) async {
    var opened = 0;
    await tester.pumpWidget(_Harness(onOpen: () => opened++));
    await _pumpUntilReady(tester);

    // First ready frame: still clear, the explanation low and transparent,
    // but the button already answers.
    expect(_barrierColor(tester)!.a, lessThan(.05));
    expect(_bubbleOpacity(tester), lessThan(.05));
    expect(_bubbleLift(tester), closeTo(8, .5));
    expect(_button.hitTestable(), findsOneWidget);
    await tester.tap(_button);
    expect(opened, 1);

    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(_barrierColor(tester)!.a, inExclusiveRange(.05, _scrim.a));
    expect(_bubbleOpacity(tester), inExclusiveRange(.05, 1));
    expect(_bubbleLift(tester), inExclusiveRange(0, 8));

    await tester.pump(PostDeeMotion.stateChange);
    expect(_barrierColor(tester), _scrim);
    expect(_bubbleOpacity(tester), 1);
    expect(_bubbleLift(tester), 0);
  });

  testWidgets(
      'two rings pulse around the button without moving it or taking taps',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(_Harness(onOpen: () => opened++));
    await _pumpUntilReady(tester);
    await tester.pump(PostDeeMotion.stateChange);
    final buttonRect = tester.getRect(_button);
    expect(buttonRect.size, const Size.square(52));
    expect(tester.getRect(_rings), buttonRect);

    // Both rings are drawn as plain strokes in the brand mint, and they
    // grow between two moments of the cycle.
    final ring = paints
      ..circle(style: PaintingStyle.stroke, strokeWidth: 2)
      ..circle(style: PaintingStyle.stroke, strokeWidth: 2);
    await tester.pump(PostDeeMotion.attentionPulse);
    expect(tester.renderObject(_rings), ring);
    expect(tester.renderObject(_rings),
        paintsExactlyCountTimes(#drawCircle, 2));
    await tester.pump(PostDeeMotion.attentionPulse ~/ 4);
    expect(tester.renderObject(_rings), ring);
    expect(tester.getRect(_button), buttonRect);
    expect(tester.binding.hasScheduledFrame, isTrue);

    // A tap where a ring is drawn, outside the button, lands on the dim.
    await tester.tapAt(buttonRect.center + const Offset(0, 34));
    expect(opened, 0);
    await tester.tap(_button);
    expect(opened, 1);

    // The loop ends with the guide.
    await tester.pumpWidget(_Harness(onOpen: () {}, showGuide: false));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion shows the settled guide with no rings',
      (tester) async {
    var opened = 0;
    await tester
        .pumpWidget(_Harness(onOpen: () => opened++, reduceMotion: true));
    await _pumpUntilReady(tester);
    expect(_barrierColor(tester), _scrim);
    expect(_bubbleOpacity(tester), 1);
    expect(_bubbleLift(tester), 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.renderObject(_rings), isNot(paints..circle()));
    final button = tester.widget<IconButton>(_button);
    expect(button.style!.side!.resolve({})!.width, 2);
    await tester.tap(_button);
    expect(opened, 1);
  });

  testWidgets('without the real button nothing is drawn, blocked or moving',
      (tester) async {
    await tester.pumpWidget(_Harness(onOpen: () {}, showTarget: false));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_barrier.hitTestable(), findsNothing);
    expect(_button.hitTestable(), findsNothing);
  });

  group('on the create-post screen', () {
    CaptionSettingsGuideStore? previousOverride;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PostDeeAuthSessionStore.instance.signIn(const AuthSession(
          userId: captionEnglishOwner, idToken: 'caption-guide-motion'));
      previousOverride = debugCaptionSettingsGuideStoreOverride;
      debugCaptionSettingsGuideStoreOverride = _UnseenGuideStore();
    });
    tearDown(() {
      debugCaptionSettingsGuideStoreOverride = previousOverride;
      PostDeeAuthSessionStore.instance.clear();
    });

    for (final dark in [false, true]) {
      testWidgets('the guide fades in and pulses (${dark ? 'dark' : 'light'})',
          (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (_directory.isNotEmpty) await _fonts(tester);
        final fixture = _MovingCaptionFixture(dark: dark);
        addTearDown(fixture.dispose);
        // The fixture's own mount settles after reaching the caption step,
        // which never happens once the rings run, so step there by hand.
        await tester.pumpWidget(fixture.app());
        await tester.pumpAndSettle();
        expect(_barrier, findsNothing);
        expect(tester.binding.hasScheduledFrame, isFalse);
        final step = _key('uploader-progress-1');
        await revealVideoEnglishControl(tester, step);
        await tester.tap(step);
        await _pumpUntilReady(tester);
        expect(tester.getCenter(_button),
            tester.getCenter(_key('uploader-ai-settings-button')));
        final theme = dark ? 'dark' : 'light';
        if (!dark) {
          // A quarter of the time is about half the eased dim.
          await tester.pump(PostDeeMotion.stateChange ~/ 4);
          expect(_barrierColor(tester)!.a, inExclusiveRange(.1, _scrim.a));
          await _capture(tester, '1-dim-halfway-$theme');
        }
        await tester.pump(PostDeeMotion.attentionPulse);
        expect(_barrierColor(tester), _scrim);
        await tester.pump(PostDeeMotion.attentionPulse ~/ 10);
        await _capture(tester, '2-rings-phase-a-$theme');
        if (!dark) {
          await tester.pump(PostDeeMotion.attentionPulse * 3 ~/ 10);
          await _capture(tester, '3-rings-phase-b-$theme');
        }

        await tester.tap(_button);
        await tester.pumpAndSettle();
        expect(_key('uploader-ai-settings-sheet'), findsOneWidget);
        expect(_key('caption-settings-guide'), findsNothing);
      });
    }
  });
}
