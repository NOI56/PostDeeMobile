import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/clip_crop_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';

/// A 1×1 transparent PNG, enough for an [Image.memory] still.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

const _tolerance = 0.002;

class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final results = <ClipEditCrop?>[];
  final stillRequests = <(int, int, int)>[];

  Future<void> open({
    String locale = 'th',
    int width = 1920,
    int height = 1080,
    ClipEditCrop? initialCrop,
    String? title,
    bool stillFails = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(locale),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                results.add(await showClipCropScreen(
                  context,
                  ClipCropRequest(
                    videoFile: File('crop-source.mp4'),
                    sourceWidth: width,
                    sourceHeight: height,
                    frameSeconds: 1.5,
                    initialCrop: initialCrop,
                    title: title,
                    frameSource: (file, timeMs, w, h) async {
                      stillRequests.add((timeMs, w, h));
                      return stillFails ? null : _png;
                    },
                  ),
                ));
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  Rect rect(String value) => tester.getRect(key(value));

  /// The box as fractions of the frame, read from the screen.
  Rect get boxFractions {
    final frame = rect('clip-crop-frame');
    final box = rect('clip-crop-box');
    return Rect.fromLTWH(
      (box.left - frame.left) / frame.width,
      (box.top - frame.top) / frame.height,
      box.width / frame.width,
      box.height / frame.height,
    );
  }

  Future<void> tap(String value) async {
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> dragFrom(Offset start, Offset by) async {
    await tester.dragFrom(start, by);
    await tester.pumpAndSettle();
  }

  bool selected(String value) =>
      tester
          .getSemantics(key(value))
          .getSemanticsData()
          .flagsCollection
          .isSelected ==
      Tristate.isTrue;
}

void _expectCrop(ClipEditCrop? crop, double left, double top, double width,
    double height, ClipCropRatio ratio) {
  expect(crop, isNotNull);
  expect(crop!.left, closeTo(left, _tolerance));
  expect(crop.top, closeTo(top, _tolerance));
  expect(crop.width, closeTo(width, _tolerance));
  expect(crop.height, closeTo(height, _tolerance));
  expect(crop.ratio, ratio);
}

void main() {
  late AuthSession previous;
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'crop-owner', idToken: 'crop-token'));
  });
  tearDown(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
  });

  // A 9:16 box on 1920x1080 is 1080 * 9 / 16 = 607.5 px wide.
  const nineWidth = 607.5 / 1920;
  const nineLeft = (1 - nineWidth) / 2;

  testWidgets('shows the title, caption, chips and the still', (tester) async {
    final h = _Harness(tester);
    await h.open(title: 'ครอบตัด · คลิป 2');
    expect(find.text('ครอบตัด · คลิป 2'), findsOneWidget);
    expect(find.text('ลากกรอบเพื่อเลือกส่วนที่จะเก็บ'), findsOneWidget);
    for (final label in ['9:16', '4:5', '1:1', 'ต้นฉบับ']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(h.key('clip-crop-still'), findsOneWidget);
    // Long side 720, upright, at the requested time.
    expect(h.stillRequests, [(1500, 720, 406)]);
    expect(find.bySemanticsLabel('กรอบครอบตัด'), findsOneWidget);
  });

  testWidgets('English copy and the default title', (tester) async {
    final h = _Harness(tester);
    await h.open(locale: 'en');
    expect(find.text('Crop'), findsOneWidget);
    expect(find.text('Drag the frame to choose what to keep'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.byTooltip('Done'), findsOneWidget);
  });

  testWidgets('a failed still leaves a plain box and cropping still works',
      (tester) async {
    final h = _Harness(tester);
    await h.open(stillFails: true);
    expect(h.key('clip-crop-still'), findsNothing);
    expect(h.key('clip-crop-frame'), findsOneWidget);
    await h.tap('clip-crop-done');
    _expectCrop(h.results.single, nineLeft, 0, nineWidth, 1,
        ClipCropRatio.portrait9x16);
  });

  testWidgets('a landscape source starts on the largest centred 9:16 box',
      (tester) async {
    final h = _Harness(tester);
    await h.open();
    expect(h.selected('clip-crop-ratio-portrait9x16'), isTrue);
    expect(h.selected('clip-crop-ratio-original'), isFalse);
    final box = h.boxFractions;
    expect(box.width, closeTo(nineWidth, _tolerance));
    expect(box.height, closeTo(1, _tolerance));
    await h.tap('clip-crop-done');
    _expectCrop(h.results.single, nineLeft, 0, nineWidth, 1,
        ClipCropRatio.portrait9x16);
  });

  testWidgets('a 9:16 source starts on the original frame', (tester) async {
    final h = _Harness(tester);
    await h.open(width: 1080, height: 1920);
    expect(h.selected('clip-crop-ratio-original'), isTrue);
    expect(h.rect('clip-crop-box'), h.rect('clip-crop-frame'));
    await h.tap('clip-crop-done');
    expect(
        h.results.single,
        const ClipEditCrop(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            ratio: ClipCropRatio.original));
  });

  testWidgets('switching to 1:1 refits the box around its centre',
      (tester) async {
    final h = _Harness(tester);
    await h.open();
    await h.tap('clip-crop-ratio-square');
    expect(h.selected('clip-crop-ratio-square'), isTrue);
    final box = h.boxFractions;
    expect(box.width, closeTo(1080 / 1920, _tolerance));
    expect(box.height, closeTo(1, _tolerance));
    await h.tap('clip-crop-ratio-portrait4x5');
    await h.tap('clip-crop-done');
    // 4:5 on 1080 high = 864 px wide.
    _expectCrop(h.results.single, (1 - 864 / 1920) / 2, 0, 864 / 1920, 1,
        ClipCropRatio.portrait4x5);
  });

  testWidgets('dragging the box moves it and stops at the frame edge',
      (tester) async {
    final h = _Harness(tester);
    await h.open();
    final before = h.rect('clip-crop-box');
    await h.dragFrom(before.center, const Offset(40, 0));
    final moved = h.rect('clip-crop-box');
    expect(moved.left - before.left, closeTo(40, 0.5));
    expect(moved.size, before.size);

    await h.dragFrom(moved.center, const Offset(300, 30));
    final frame = h.rect('clip-crop-frame');
    expect(h.rect('clip-crop-box').right, closeTo(frame.right, 0.5));
    expect(h.rect('clip-crop-box').top, closeTo(frame.top, 0.5));

    await h.tap('clip-crop-done');
    _expectCrop(h.results.single, 1 - nineWidth, 0, nineWidth, 1,
        ClipCropRatio.portrait9x16);
  });

  testWidgets('a drag outside the box does nothing', (tester) async {
    final h = _Harness(tester);
    await h.open();
    final before = h.rect('clip-crop-box');
    final frame = h.rect('clip-crop-frame');
    await h.dragFrom(
        Offset(frame.left + 10, frame.center.dy), const Offset(60, 0));
    expect(h.rect('clip-crop-box'), before);
  });

  testWidgets('a corner drag resizes from the opposite corner, keeping 9:16',
      (tester) async {
    final h = _Harness(tester);
    await h.open();
    final before = h.rect('clip-crop-box');
    await h.dragFrom(
        before.bottomRight - const Offset(4, 4), const Offset(-40, -40));
    final after = h.rect('clip-crop-box');
    expect(after.topLeft.dx, closeTo(before.left, 0.5));
    expect(after.topLeft.dy, closeTo(before.top, 0.5));
    expect(after.width, lessThan(before.width));
    expect(after.width / after.height, closeTo(9 / 16, 0.01));

    // Shrinking far stops at 20% of the largest box.
    await h.dragFrom(
        after.bottomRight - const Offset(4, 4), const Offset(-300, -600));
    final smallest = h.rect('clip-crop-box');
    expect(smallest.width, closeTo(before.width * 0.2, 0.5));
    expect(smallest.left, closeTo(before.left, 0.5));

    // Growing past the frame stops at the frame.
    await h.dragFrom(
        smallest.topLeft + const Offset(4, 4), const Offset(-400, -400));
    final frame = h.rect('clip-crop-frame');
    final grown = h.rect('clip-crop-box');
    expect(grown.bottomRight.dx, closeTo(smallest.right, 0.5));
    expect(grown.bottomRight.dy, closeTo(smallest.bottom, 0.5));
    expect(grown.top, greaterThanOrEqualTo(frame.top - 0.5));
    expect(grown.left, greaterThanOrEqualTo(frame.left - 0.5));

    await h.tap('clip-crop-done');
    final crop = h.results.single!;
    expect(crop.ratio, ClipCropRatio.portrait9x16);
    expect(crop.isValid, isTrue);
    expect(crop.width * 1920 / (crop.height * 1080), closeTo(9 / 16, 0.01));
  });

  testWidgets('original covers the frame and ignores drags', (tester) async {
    final h = _Harness(tester);
    await h.open();
    await h.tap('clip-crop-ratio-original');
    expect(h.rect('clip-crop-box'), h.rect('clip-crop-frame'));
    await h.dragFrom(h.rect('clip-crop-box').center, const Offset(-50, 0));
    expect(h.rect('clip-crop-box'), h.rect('clip-crop-frame'));
    await h.tap('clip-crop-done');
    expect(
        h.results.single,
        const ClipEditCrop(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            ratio: ClipCropRatio.original));
  });

  testWidgets('close returns nothing', (tester) async {
    final h = _Harness(tester);
    await h.open();
    await h.dragFrom(h.rect('clip-crop-box').center, const Offset(40, 0));
    await h.tap('clip-crop-close');
    expect(h.results, [null]);
    expect(h.key('clip-crop-screen'), findsNothing);
  });

  testWidgets('a saved crop is restored', (tester) async {
    final h = _Harness(tester);
    const saved = ClipEditCrop(
        left: 0.1,
        top: 0,
        width: 1080 / 1920,
        height: 1,
        ratio: ClipCropRatio.square);
    await h.open(initialCrop: saved);
    expect(h.selected('clip-crop-ratio-square'), isTrue);
    await h.tap('clip-crop-done');
    _expectCrop(h.results.single, 0.1, 0, 1080 / 1920, 1, ClipCropRatio.square);
  });

  testWidgets('a free crop opens on the nearest shape inside it',
      (tester) async {
    final h = _Harness(tester);
    // 480 x 972 px: closest to 9:16.
    const free = ClipEditCrop(left: 0.2, top: 0.05, width: 0.25, height: 0.9);
    await h.open(initialCrop: free);
    expect(h.selected('clip-crop-ratio-portrait9x16'), isTrue);
    await h.tap('clip-crop-done');
    final crop = h.results.single!;
    expect(crop.ratio, ClipCropRatio.portrait9x16);
    expect(crop.width * 1920 / (crop.height * 1080), closeTo(9 / 16, 0.01));
    expect(crop.left, greaterThanOrEqualTo(0.2 - _tolerance));
    expect(crop.left + crop.width, lessThanOrEqualTo(0.45 + _tolerance));
    expect(crop.width, closeTo(0.25, _tolerance));
  });

  testWidgets('a saved original crop opens on original', (tester) async {
    final h = _Harness(tester);
    await h.open(
        initialCrop: const ClipEditCrop(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            ratio: ClipCropRatio.original));
    expect(h.selected('clip-crop-ratio-original'), isTrue);
  });

  testWidgets('an account change closes the screen without a crop',
      (tester) async {
    final h = _Harness(tester);
    await h.open();
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'another-owner', idToken: 'another-token'));
    await tester.pumpAndSettle();
    expect(h.key('clip-crop-screen'), findsNothing);
    expect(h.results, [null]);
  });
}
