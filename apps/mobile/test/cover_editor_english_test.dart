import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/cover_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/cover_frame_stills.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
// Uses the same native seam as the accepted preview test fake.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart'
    show PreviewEnglishPlatform, expectPreviewEnglishReadable;

class CoverEnglishPlatform extends PreviewEnglishPlatform {
  CoverEnglishPlatform() {
    duration = const Duration(seconds: 20);
  }
}

class CoverEnglishResult extends CoverEditorResult {
  CoverEnglishResult(
      {required super.design,
      super.durationMs,
      super.localImagePath = 'fake-cover-result.png',
      super.sizeBytes = 32});
  int cleanups = 0;
  @override
  Future<void> cleanupTemporaryFiles() async {
    cleanups++;
  }
}

class CoverEnglishFixture {
  CoverEnglishFixture(
      {Locale locale = const Locale('en'), this.dark = false, this.scale = 1})
      : language = ValueNotifier(locale);
  final ValueNotifier<Locale> language;
  final bool dark;
  final double scale;
  final native = CoverEnglishPlatform();
  final requests = <CoverImageRequest>[];
  final savedResults = <CoverEditorResult>[];
  final routeResults = <CoverEditorResult?>[];
  String videoName = 'คลิปภาพปกของลูกค้า.mp4';
  File video = File('fake-cover-video.mp4');
  List<SocialPlatform> platforms = const [
    SocialPlatform.tiktok,
    SocialPlatform.youtubeShorts,
    SocialPlatform.instagramReels,
    SocialPlatform.facebookReels
  ];
  CoverEditorResult? initialResult;
  double? probeSeconds = 20;
  int probeReads = 0;
  Future<double?>? probeGate;
  Object? processError;
  Future<CoverEditorResult>? processGate;
  Future<CoverEditorResult> Function(CoverImageRequest)? processor;
  CoverEnglishResult? lastResult;
  bool bareMaterialApp = false;
  double? pictureAspectRatio;
  // No FFmpeg in widget tests: the strip's stills come from here. Null
  // leaves the screen's own reader.
  CoverFrameStillReader? readFrameStill = (_, __) async => null;

  CoverEditorScreen screen() => CoverEditorScreen(
      videoFile: video,
      videoName: videoName,
      platforms: platforms,
      initialResult: initialResult,
      pictureAspectRatio: pictureAspectRatio,
      readFrameStill: readFrameStill == null
          ? null
          : (file, timeMs) => readFrameStill!(file, timeMs),
      probeDuration: (_) async {
        probeReads++;
        return probeGate == null ? probeSeconds : await probeGate!;
      },
      processCover: (request) async {
        requests.add(request);
        if (processor != null) return processor!(request);
        if (processError != null) throw processError!;
        if (processGate != null) return await processGate!;
        return lastResult = CoverEnglishResult(
            design: request.design, durationMs: request.durationMs);
      },
      onSaved: savedResults.add);

  Widget app() => ValueListenableBuilder<Locale>(
      valueListenable: language,
      builder: (_, locale, __) {
        AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
        return MaterialApp(
            locale: locale,
            supportedLocales: PostDeeLocalizations.supportedLocales,
            localizationsDelegates: [
              if (!bareMaterialApp) PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true),
                child: child!),
            home: Builder(
                builder: (context) => Scaffold(
                    body: TextButton(
                        key: const ValueKey('cover-english-open'),
                        onPressed: () async {
                          final result = await Navigator.of(context)
                              .push<CoverEditorResult>(
                                  MaterialPageRoute(builder: (_) => screen()));
                          routeResults.add(result);
                        },
                        child: const Text('Open cover fixture')))));
      });

  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    // Store the platform interface through the same public test seam as preview.
    _savedPlatform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = native;
    await tester.pumpWidget(app());
    await tester.tap(find.byKey(const ValueKey('cover-english-open')));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  VideoPlayerPlatform? _savedPlatform;

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  void dispose() {
    if (_savedPlatform != null) VideoPlayerPlatform.instance = _savedPlatform!;
    language.dispose();
  }
}

Finder get coverEnglishScroll => find
    .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
    .first;

Future<void> revealCoverEnglish(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    tester.state<ScrollableState>(coverEnglishScroll).position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(finder, 180,
        scrollable: coverEnglishScroll);
  }
  await tester.ensureVisible(finder);
  await tester.pump();
}

Future<void> tapCoverEnglish(WidgetTester tester, String key,
    {bool settle = true}) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final finder = find.byKey(ValueKey(key));
  await revealCoverEnglish(tester, finder);
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> loadCoverEnglishFonts() async {
  for (final family in ['Anuphan', 'Prompt']) {
    final loader = FontLoader(family);
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle
          .load('assets/fonts/${family.toLowerCase()}/$family-$weight.ttf'));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(loadCoverEnglishFonts);
  Future<CoverEnglishFixture> mount(WidgetTester tester,
      [CoverEnglishFixture? value]) async {
    final fixture = value ?? CoverEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    return fixture;
  }

  testWidgets(
      'English cover page explains frame selection without changing media',
      (tester) async {
    final fixture = CoverEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.text('Choose cover'), findsOneWidget);
    expect(find.text('Choose a cover frame'), findsNothing);
    await revealCoverEnglish(
        tester, find.byKey(const ValueKey('cover-frame-instruction')));
    expect(find.text('Slide to choose a frame from your video'), findsOneWidget);
    expect(
        find.text(
            'Move the slider to preview a frame, then use it as your cover.'),
        findsNothing);
    expect(fixture.requests, isEmpty);
    expect(fixture.native.sources, hasLength(1));
  });

  testWidgets('English cover page offers no text or style controls',
      (tester) async {
    final fixture = CoverEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    final capability =
        find.byKey(const ValueKey('cover-platform-capability-notice'));
    await revealCoverEnglish(tester, capability);
    expect(find.byType(TextField, skipOffstage: false), findsNothing);
    expect(find.byType(ChoiceChip, skipOffstage: false), findsNothing);
    for (final removed in [
      'Cover text (optional)',
      'Font',
      'Weight and size',
      'Text color',
      'Text background',
      'Text position',
    ]) {
      expect(find.text(removed, skipOffstage: false), findsNothing,
          reason: removed);
    }
    for (final line in [
      '• Instagram Reels: Uses the selected frame as the cover',
      '• Facebook Reels: Facebook may use a different frame as the cover',
      ('• TikTok: Direct post uses the selected frame; for a TikTok draft, '
          'choose the cover in TikTok'),
      '• YouTube Shorts: Choose the cover in the YouTube app',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
    await revealCoverEnglish(tester, find.text('Use this cover'));
    expect(find.text('Use this cover'), findsOneWidget);
    expect(fixture.requests, isEmpty);
  });

  testWidgets('export sends only the safe final frame', (tester) async {
    final fixture = await mount(
        tester,
        CoverEnglishFixture()
          ..initialResult = CoverEnglishResult(
              design: const CoverDesign(coverFrameTimeMs: 20000)));
    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);
    expect(tester.widget<Slider>(frame).max, 19900);
    expect(tester.widget<Slider>(frame).value, 19900);
    await tapCoverEnglish(tester, 'cover-save-button');
    final request = fixture.requests.single;
    expect(request.fileName, fixture.videoName);
    expect(request.videoFile.path, fixture.video.path);
    expect(request.durationMs, 20000);
    expect(request.sourceKind, CoverSourceKind.videoFrame);
    expect(request.sourceImageFile, isNull);
    expect(request.design.text, isEmpty);
    expect(request.design.coverFrameTimeMs, 19900);
    expect(fixture.savedResults.single, same(fixture.routeResults.single));
    expect(fixture.native.sources, hasLength(1));
    expect(fixture.native.played, isEmpty);
  });

  testWidgets(
      'a cover decorated by an earlier build keeps only its frame across '
      'locale changes', (tester) async {
    const design = CoverDesign(
        coverFrameTimeMs: 4200,
        text: 'ข้อความเดิม',
        fontFamily: CoverFontFamily.anuphan,
        fontWeight: 600,
        fontSize: 40,
        textColor: Color(0xFF123456),
        backgroundColor: Color(0x88112233),
        dx: .33,
        dy: .66);
    final fixture = await mount(
        tester,
        CoverEnglishFixture()
          ..initialResult = CoverEnglishResult(design: design));
    expect(find.text('ข้อความเดิม', skipOffstage: false), findsNothing);
    fixture.language.value = const Locale('th');
    await tester.pump();
    fixture.language.value = const Locale('en');
    await tester.pump();
    await tapCoverEnglish(tester, 'cover-save-button');
    final saved = fixture.requests.single.design;
    expect(saved.coverFrameTimeMs, 4200);
    expect(saved.text, isEmpty);
    expect(saved.fontFamily, const CoverDesign().fontFamily);
    expect(saved.fontWeight, const CoverDesign().fontWeight);
    expect(saved.fontSize, const CoverDesign().fontSize);
    expect(saved.textColor, const CoverDesign().textColor);
    expect(saved.backgroundColor, const CoverDesign().backgroundColor);
    expect(saved.dx, const CoverDesign().dx);
    expect(saved.dy, const CoverDesign().dy);
    expect(fixture.native.seeks, contains(const Duration(milliseconds: 4200)));
  });

  testWidgets('live locale keeps the selected frame', (tester) async {
    final fixture = await mount(tester);
    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);
    tester.widget<Slider>(frame).onChanged!(14500);
    tester.widget<Slider>(frame).onChangeEnd!(14500);
    // Let the seek queue finish its short wait for the picture.
    await tester.pump(const Duration(milliseconds: 150));
    fixture.language.value = const Locale('th');
    await tester.pump();
    fixture.language.value = const Locale('en');
    await tester.pump();
    await revealCoverEnglish(tester, frame);
    expect(tester.widget<Slider>(frame).value, 14500);
    expect(fixture.native.sources, hasLength(1));
    expect(fixture.probeReads, 1);
    expect(fixture.requests, isEmpty);
  });

  testWidgets('unavailable motion preview still allows a timed cover export',
      (tester) async {
    final value = CoverEnglishFixture();
    value.native.failFirstInitialization = true;
    final fixture = await mount(tester, value);
    final message = find.text(
        'Video preview is unavailable. You can still choose a frame and create a cover.');
    await revealCoverEnglish(tester, message);
    expect(message, findsOneWidget);
    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);
    final slider = tester.widget<Slider>(frame);
    expect(slider.max, 19900);
    slider.onChanged!(14500);
    slider.onChangeEnd!(14500);
    await tester.pump();
    await tapCoverEnglish(tester, 'cover-save-button');
    expect(fixture.requests.single.design.coverFrameTimeMs, 14500);
    expect(fixture.requests.single.durationMs, 20000);
    expect(fixture.savedResults, hasLength(1));
    expect(fixture.native.played, isEmpty);
  });

  testWidgets('the preview says it is loading until the first frame is ready',
      (tester) async {
    final pending = Completer<void>();
    final fixture = CoverEnglishFixture();
    fixture.native.firstCreationGate = pending;
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 400));
    final loading = find.byKey(const ValueKey('cover-preview-loading'));
    expect(loading, findsOneWidget);
    expect(
        find.descendant(
            of: loading, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    expect(find.text('Loading video...'), findsOneWidget);
    expect(find.byKey(const ValueKey('cover-preview-retry')), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(loading, findsNothing);
    expect(find.text('Loading video...'), findsNothing);
  });

  testWidgets('a failed preview offers a retry that opens the video again',
      (tester) async {
    final value = CoverEnglishFixture();
    value.native.failFirstInitialization = true;
    final fixture = await mount(tester, value);
    const unavailable =
        'Video preview is unavailable. You can still choose a frame and create a cover.';
    expect(find.byKey(const ValueKey('cover-preview-loading')), findsNothing);
    expect(find.byKey(const ValueKey('cover-preview-failed')), findsOneWidget);
    await revealCoverEnglish(tester, find.text(unavailable));
    expect(find.text(unavailable), findsOneWidget);
    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);
    tester.widget<Slider>(frame).onChanged!(6000);
    tester.widget<Slider>(frame).onChangeEnd!(6000);
    await tester.pump();

    await tapCoverEnglish(tester, 'cover-preview-retry');
    expect(fixture.native.sources, hasLength(2));
    expect(find.byKey(const ValueKey('cover-preview-failed')), findsNothing);
    expect(find.byKey(const ValueKey('cover-preview-loading')), findsNothing);
    expect(find.text(unavailable), findsNothing);
    await revealCoverEnglish(tester, frame);
    expect(tester.widget<Slider>(frame).value, 6000);
    expect(fixture.requests, isEmpty);
  });

  testWidgets('Thai preview loading and retry copy', (tester) async {
    final pending = Completer<void>();
    final fixture = CoverEnglishFixture(locale: const Locale('th'));
    fixture.native.firstCreationGate = pending;
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('กำลังโหลดวิดีโอ...'), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('กำลังโหลดวิดีโอ...'), findsNothing);

    final failing = CoverEnglishFixture(locale: const Locale('th'));
    failing.native.failFirstInitialization = true;
    await fixture.close(tester);
    addTearDown(failing.dispose);
    addTearDown(() => failing.close(tester));
    await failing.mount(tester);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('cover-preview-retry')),
            matching: find.text('ลองใหม่')),
        findsOneWidget);
  });

  testWidgets('cover error box takes its colours from the theme tokens in dark',
      (tester) async {
    final value = CoverEnglishFixture(dark: true);
    value.native.failFirstInitialization = true;
    await mount(tester, value);
    final message = find.text(
        'Video preview is unavailable. You can still choose a frame and create a cover.');
    await revealCoverEnglish(tester, message);
    expect(message, findsOneWidget);

    final box = tester.widget<Container>(
        find.ancestor(of: message, matching: find.byType(Container)).first);
    final decoration = box.decoration! as BoxDecoration;
    expect(decoration.color, AppTheme.statusWaitingBackground);
    expect(decoration.color, isNot(const Color(0xFFFFF3E0)));
    expect((decoration.border! as Border).top.color,
        AppTheme.warning.withValues(alpha: 0.45));
    expect(tester.widget<Text>(message).style?.color, AppTheme.warning);
  });

  testWidgets(
      'choosing a frame during native initialization does not create another '
      'player', (tester) async {
    final pending = Completer<void>();
    final fixture = CoverEnglishFixture();
    fixture.native.firstCreationGate = pending;
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    // The loading spinner keeps animating while the player is held.
    await fixture.mount(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 400));
    final frame = find.byKey(const ValueKey('cover-frame-slider'));
    await revealCoverEnglish(tester, frame);
    tester.widget<Slider>(frame).onChanged!(5000);
    tester.widget<Slider>(frame).onChangeEnd!(5000);
    // Let the seek queue finish its short wait for the picture.
    await tester.pump(const Duration(milliseconds: 150));
    fixture.language.value = const Locale('th');
    await tester.pump();
    fixture.language.value = const Locale('en');
    await tester.pump();
    expect(tester.widget<Slider>(frame).value, 5000);
    expect(fixture.native.sources, hasLength(1));
    pending.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(frame).value, 5000);
    expect(fixture.native.sources, hasLength(1));
    expect(fixture.requests, isEmpty);
  });

  testWidgets('plain MaterialApp preserves original Thai cover presentation',
      (tester) async {
    final fixture =
        await mount(tester, CoverEnglishFixture()..bareMaterialApp = true);
    expect(find.text('เลือกหน้าปก'), findsOneWidget);
    expect(find.text('ใช้หน้าปกนี้'), findsOneWidget);
    expect(find.text('เลื่อนเลือกภาพจากคลิป'), findsOneWidget);
    expect(find.text('Choose cover'), findsNothing);
    expect(fixture.requests, isEmpty);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'narrow real-font 2x controls and saving states are readable ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final pending = Completer<CoverEditorResult>();
      final fixture = await mount(
          tester,
          CoverEnglishFixture(dark: dark, scale: 2)
            ..processGate = pending.future);
      expectPreviewEnglishReadable(tester, find.text('Choose cover'));
      for (final value in [
        'Slide to choose a frame from your video',
      ]) {
        final text = find.text(value);
        await revealCoverEnglish(tester, text);
        expectPreviewEnglishReadable(tester, text);
      }
      final frame = find.byKey(const ValueKey('cover-frame-slider'));
      await revealCoverEnglish(tester, frame);
      expect(frame.hitTestable(), findsOneWidget);
      await tester.drag(frame, const Offset(45, 0));
      await tester.pump(const Duration(milliseconds: 120));
      expect(fixture.native.seeks.last, greaterThan(Duration.zero));
      expect(tester.takeException(), isNull);
      final capability =
          find.byKey(const ValueKey('cover-platform-capability-notice'));
      await revealCoverEnglish(tester, capability);
      for (final element in find
          .descendant(of: capability, matching: find.byType(Text))
          .evaluate()
          .toList()) {
        final finder = find.byWidget(element.widget);
        await revealCoverEnglish(tester, finder);
        expectPreviewEnglishReadable(tester, finder);
      }
      expectPreviewEnglishReadable(tester, find.text('Use this cover'));
      await tapCoverEnglish(tester, 'cover-save-button', settle: false);
      expectPreviewEnglishReadable(tester, find.text('Creating cover...'));
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('cover-save-button')))
              .onPressed,
          isNull);
      pending.completeError(StateError('fake processor failure'));
      await tester.pumpAndSettle();
      final error = find.text('Could not create the cover. Please try again.');
      await revealCoverEnglish(tester, error);
      expectPreviewEnglishReadable(tester, error);
      expect(fixture.requests, hasLength(1));
      expect(fixture.savedResults, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
