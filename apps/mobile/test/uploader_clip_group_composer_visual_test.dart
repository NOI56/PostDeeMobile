import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_card.dart';
import 'package:postdee_mobile/features/uploader/caption_quota_strip.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart';

const _captureDirectory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('actual-caption-composer-capture');
const _sourceId = 'visual-source';
const _fullId = 'visual-full';
const _firstId = 'visual-first';
const _secondId = 'visual-second';
final _now = DateTime.utc(2026, 11, 5, 10);

class _ComposerVisualFixture extends VideoEnglishFixture {
  _ComposerVisualFixture({required super.locale, super.dark, super.scale});

  final durations = <String, double>{};
  late final String sharedCaption;

  Future<void> seed({bool split = true, String? caption}) async {
    final english = language.value.languageCode == 'en';
    sharedCaption = caption ??
        (english
            ? 'Visual fixture: a complete product demonstration with care '
                'instructions, practical examples and the details a customer needs '
                'before choosing the right product for their home.'
            : 'ข้อมูลทดสอบภาพ: สาธิตสินค้าแบบครบถ้วน พร้อมวิธีดูแล '
                'ตัวอย่างการใช้งานจริง และรายละเอียดสำหรับช่วยเลือกสินค้า'
                'ให้เหมาะกับพื้นที่ในบ้าน สอบถามข้อมูลเพิ่มเติมได้ก่อนตัดสินใจ');
    if (!split) {
      final video = makeVideo('$_sourceId.mp4', duration: 180);
      durations[video.path] = 180;
      await store.saveDraft(PublishDraftSaveRequest(
        id: _sourceId,
        createdAt: _now,
        updatedAt: _now,
        videoFile: File(video.path),
        videoName: english
            ? 'Visual fixture - Product demonstration.mp4'
            : 'ข้อมูลทดสอบภาพ สาธิตสินค้า.mp4',
        videoSizeBytes: video.sizeBytes,
        videoWidth: video.width,
        videoHeight: video.height,
        caption: sharedCaption,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: {
          'TIKTOK',
          'YOUTUBE_SHORTS',
          'INSTAGRAM_REELS',
          'FACEBOOK_REELS'
        },
      ));
      initialDraftId = _sourceId;
      return;
    }
    final items = [
      ClipGroupItem(
        draftId: _firstId,
        index: 0,
        sourceStartSeconds: 0,
        sourceEndSeconds: 90,
        platformApiValues: {'FACEBOOK_REELS'},
      ),
      ClipGroupItem(
        draftId: _fullId,
        index: 1,
        sourceStartSeconds: 0,
        sourceEndSeconds: 180,
        platformApiValues: {'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'},
      ),
      ClipGroupItem(
        draftId: _secondId,
        index: 2,
        sourceStartSeconds: 90,
        sourceEndSeconds: 180,
        platformApiValues: {'FACEBOOK_REELS'},
      ),
    ];
    for (final id in [_sourceId, ...items.map((item) => item.draftId)]) {
      final item = items.where((item) => item.draftId == id).firstOrNull;
      final duration = item?.durationSeconds ?? 180.0;
      final video = makeVideo('$id.mp4', duration: duration);
      durations[video.path] = duration;
      await store.saveDraft(PublishDraftSaveRequest(
        id: id,
        createdAt: _now,
        updatedAt: _now,
        videoFile: File(video.path),
        videoName: english
            ? 'Visual fixture - Product demonstration and complete care '
                'instructions - $id.mp4'
            : 'ข้อมูลทดสอบภาพ สาธิตสินค้าและวิธีดูแลอย่างละเอียด $id.mp4',
        videoSizeBytes: video.sizeBytes,
        videoWidth: video.width,
        videoHeight: video.height,
        caption: id == _sourceId ? 'Retained backup caption' : sharedCaption,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: item?.platformApiValues ??
            {'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'},
        clipGroupId: 'visual-caption-set',
        isClipGroupSource: id == _sourceId,
      ));
    }
    final group = ClipGroupDraft(
      id: 'visual-caption-set',
      ownerUserId: videoEnglishOwner,
      sourceDraftId: _sourceId,
      title: english
          ? 'Visual fixture - Complete product demonstration and care instructions'
          : 'ข้อมูลทดสอบภาพ สาธิตสินค้าและวิธีดูแลอย่างละเอียด',
      sharedCaption: sharedCaption,
      deliveryMode: ClipGroupDeliveryMode.immediate,
      items: items,
      createdAt: _now,
      updatedAt: _now,
    );
    await store.saveClipGroup(
      ClipGroupDraft.fromJson(
          jsonDecode(jsonEncode(group.toJson())) as Map<String, dynamic>),
      expectedRevision: null,
    );
    initialDraftId = _sourceId;
  }

  @override
  Widget app() => RepaintBoundary(key: _captureKey, child: super.app());

  @override
  UploaderScreen screen() => UploaderScreen(
        fullScreen: true,
        draftStore: store,
        initialDraftId: initialDraftId,
        enableRevenueCatBilling: false,
        now: () => _now,
        readVideoMetadata: (path) async => VideoDimensions(
            width: 1080, height: 1920, durationSeconds: durations[path]),
        probePublishMedia: probeValidPublishMedia,
        loadSubscription: () async => quota,
        loadPostQuota: () async => quota,
        loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'PRO',
          quota: RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120),
        ),
        loadSocialConnections: () async => [
          for (final p in [
            'TIKTOK',
            'YOUTUBE_SHORTS',
            'INSTAGRAM_REELS',
            'FACEBOOK_REELS'
          ])
            SocialConnectionResult(
                platform: p,
                connected: true,
                displayName: 'Visual $p',
                externalAccountId: 'account-$p',
                connectionId: 'connection-$p',
                connectionRevision: 'revision-$p'),
        ],
        loadSocialPublishingReadiness: () async => [
          for (final p in [
            'TIKTOK',
            'YOUTUBE_SHORTS',
            'INSTAGRAM_REELS',
            'FACEBOOK_REELS'
          ])
            SocialPublishingConnectionReadiness(
                platform: p,
                state: SocialPublishingState.ready,
                connectionId: 'connection-$p',
                connectionRevision: 'revision-$p'),
        ],
        createUpload: (_) async {
          apiWrites++;
          throw StateError('Visual checks must not upload');
        },
        createPost: (_) async {
          apiWrites++;
          throw StateError('Visual checks must not publish');
        },
        generateRealClipCaption: (_) async {
          apiWrites++;
          throw StateError('Visual checks must not generate captions');
        },
      );
}

Finder _key(String value) => find.byKey(ValueKey(value));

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

Future<void> _tap(WidgetTester tester, String key) async {
  if (_key(key).evaluate().isEmpty) {
    await revealVideoEnglishControl(tester, _key(key));
  }
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: 'Before tapping $key');
  FlutterErrorDetails? layoutError;
  final previousHandler = FlutterError.onError;
  try {
    FlutterError.onError = (details) {
      layoutError ??= details;
      previousHandler?.call(details);
    };
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  } finally {
    FlutterError.onError = previousHandler;
  }
  expect(tester.takeException(), isNull,
      reason: 'After tapping $key\n${layoutError ?? ''}');
}

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  if (_captureDirectory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(_key(_captureKey.value));
  await tester.runAsync(() async {
    final bitmap = await boundary.toImage(pixelRatio: 2);
    try {
      final png = await bitmap.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory(_captureDirectory);
      await directory.create(recursive: true);
      await File('${directory.path}${Platform.pathSeparator}$name.png')
          .writeAsBytes(png!.buffer.asUint8List());
    } finally {
      bitmap.dispose();
    }
  });
}

Future<Map<String, Rect>> _captionLayout(WidgetTester tester) async {
  final controls = {
    'generate': _key('uploader-ai-generate-button'),
    'settings': _key('uploader-ai-settings-button'),
    'main': _key('uploader-caption-field'),
    'separate': _key('uploader-platform-captions-toggle'),
    'quota': find.byType(CaptionQuotaStrip),
  };
  final rectangles = <String, Rect>{};
  for (final entry in controls.entries) {
    await revealVideoEnglishControl(tester, entry.value);
    final scroll = tester.state<ScrollableState>(uploaderMainScroll).position;
    rectangles[entry.key] =
        tester.getRect(entry.value).translate(0, scroll.pixels);
  }
  rectangles['back'] = tester.getRect(_key('uploader-wizard-back'));
  rectangles['next'] = tester.getRect(_key('uploader-wizard-next'));
  expect(rectangles['generate']!.bottom,
      lessThanOrEqualTo(rectangles['main']!.top));
  expect(rectangles['main']!.bottom,
      lessThanOrEqualTo(rectangles['separate']!.top));
  expect(rectangles['separate']!.bottom,
      lessThanOrEqualTo(rectangles['quota']!.top));
  return rectangles;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    final previousMode =
        AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
    sessions.signIn(AuthSession.authenticated(
        userId: videoEnglishOwner, idToken: 'offline-composer-visual'));
    addTearDown(() {
      previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
      AppTheme.applyThemeMode(previousMode);
    });
  });

  testWidgets(
      'split shared caption hides counters and still blocks review overflow',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = _ComposerVisualFixture(locale: const Locale('en'));
    addTearDown(fixture.dispose);
    await fixture.seed(caption: 'A valid shared caption');
    await fixture.mount(tester);
    await goToUploaderStep(tester, 1);
    final main = _key('uploader-caption-field');
    await revealVideoEnglishControl(tester, main);
    expect(_key('uploader-caption-limits'), findsNothing);
    await tester.enterText(main, 'x' * 2201);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(main).decoration!.error, isNotNull);
    // The caption's Next runs the review check; a caption over its limit
    // keeps the seller on the caption step.
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('uploader-step-body-3'), findsNothing);
    expect(_key('clip-group-embedded-review'), findsNothing);
    expect(_key('uploader-step-caption'), findsOneWidget);
    expect(find.textContaining('2,200'), findsWidgets);
    await revealVideoEnglishControl(tester, main);
    expect(tester.widget<TextField>(main).controller!.text, 'x' * 2201);
    expect(_key('uploader-caption-limits'), findsNothing);
    await tester.enterText(main, 'A corrected shared caption');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _tap(tester, 'uploader-wizard-next');
    expect(_key('clip-group-embedded-review'), findsOneWidget);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['th', 'en']) {
    for (final dark in [false, true]) {
      testWidgets(
          'normal and split caption layout match $language dark=$dark at 320dp',
          (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _fonts(tester);
        Map<String, Rect>? normalLayout;
        for (final split in [false, true]) {
          final fixture = _ComposerVisualFixture(
              locale: Locale(language), dark: dark, scale: 1.3);
          addTearDown(fixture.dispose);
          await fixture.seed(
              split: split,
              caption: language == 'th'
                  ? 'แคปชั่นเดียวกันทุกช่องทาง พร้อมรายละเอียดสินค้า'
                  : 'One caption for every channel with product details');
          await fixture.mount(tester);
          final wizard = tester.state(find.byType(UploaderScreen));
          await goToUploaderStep(tester, 0);
          expect(_key('uploader-step-body-0'), findsOneWidget);
          await goToUploaderStep(tester, 1);
          expect(tester.state(find.byType(UploaderScreen)), same(wizard));
          expect(_key('uploader-caption-limits'), findsNothing);
          final layout = await _captionLayout(tester);
          if (normalLayout == null) {
            normalLayout = layout;
            expect(_key('clip-group-part-numbers-toggle'), findsNothing);
          } else {
            // A set adds its part-number switch and the parts' opening
            // lines (2026-12-10) under "separate captions", which moves only
            // the quota strip down.
            final partNumbers = tester.getSize(find
                        .ancestor(
                            of: _key('clip-group-part-numbers-toggle'),
                            matching: find.byType(PostDeeCard))
                        .first)
                    .height +
                AppTheme.spaceMd +
                tester.getSize(_key('clip-group-part-openings')).height;
            for (final control in layout.keys) {
              final actual = layout[control]!;
              final expected = normalLayout[control]!;
              final shift = control == 'quota'
                  ? partNumbers + AppTheme.spaceMd
                  : 0.0;
              for (final edge in [
                (actual.left, expected.left),
                (actual.top, expected.top + shift),
                (actual.width, expected.width),
                (actual.height, expected.height),
              ]) {
                expect(edge.$1, closeTo(edge.$2, 0.5),
                    reason: '$control must keep the same position and size');
              }
            }
          }
          tester.state<ScrollableState>(uploaderMainScroll).position.jumpTo(0);
          await tester.pumpAndSettle();
          final name = '${split ? 'split' : 'normal'}-$language-'
              '${dark ? 'dark' : 'light'}-320';
          await _capture(tester, '$name-shared-layout');
          await _tap(tester, 'uploader-platform-captions-toggle');
          final picker = _key(split
              ? 'clip-group-caption-platform'
              : 'uploader-caption-platform');
          await revealVideoEnglishControl(tester, picker);
          final dropdown = tester.widget<DropdownButton<SocialPlatform>>(
              find.descendant(
                  of: picker,
                  matching: find.byType(DropdownButton<SocialPlatform>)));
          // Split lists the set's own channels (these four); the normal
          // composer lists every caption channel, Threads included.
          expect(
              dropdown.items!.map((item) => item.value),
              split
                  ? captionPlatforms
                      .where((platform) => platform != SocialPlatform.threads)
                  : captionPlatforms,
              reason:
                  'Normal and split must list TikTok, YouTube, Instagram, Facebook');
          expect(tester.state<FormFieldState<SocialPlatform>>(picker).value,
              SocialPlatform.tiktok);
          await _capture(tester, '$name-category-layout');
          expect(fixture.apiWrites, 0);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
      });
    }
  }

  for (final mode in [
    (
      name: 'th-light-390',
      language: 'th',
      dark: false,
      width: 390.0,
      scale: 1.0
    ),
    (
      name: 'en-dark-320-large',
      language: 'en',
      dark: true,
      width: 320.0,
      scale: 2.0
    ),
  ]) {
    testWidgets('actual normal composer real fonts ${mode.name}',
        (tester) async {
      tester.view.physicalSize = Size(mode.width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _fonts(tester);
      final fixture = _ComposerVisualFixture(
          locale: Locale(mode.language), dark: mode.dark, scale: mode.scale);
      addTearDown(fixture.dispose);
      await fixture.seed();
      final writes = fixture.store.savedRequests.length;
      await fixture.mount(tester);
      expect(tester.takeException(), isNull, reason: 'Initial normal Caption');
      expect(find.byType(UploaderScreen), findsOneWidget);
      expect(find.byType(ClipGroupReviewScreen), findsNothing);
      final state = tester.state(find.byType(UploaderScreen));
      expect(_key('uploader-step-caption'), findsOneWidget);
      expect(_key('clip-group-caption-scopes'), findsNothing);
      expect(_key('clip-group-separate-captions-toggle'), findsNothing);
      expect(_key('clip-group-caption-scope-$_sourceId'), findsNothing);
      expect(_key('uploader-ai-generate-button'), findsOneWidget);
      expect(_key('uploader-ai-settings-button'), findsOneWidget);
      await _capture(tester, '${mode.name}-all');
      final customFull = mode.language == 'th'
          ? 'แคปชั่นเดียวกันทุกตอน พร้อมรายละเอียดเพิ่มเติมสำหรับผู้ชม '
              'และวิธีเลือกสินค้าให้เหมาะกับการใช้งาน'
          : 'Visual fixture: one caption for every part with detailed product '
              'information and care instructions.';
      await revealVideoEnglishControl(tester, _key('uploader-caption-field'));
      await tester.enterText(_key('uploader-caption-field'), customFull);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Long full-clip caption');
      await _capture(tester, '${mode.name}-shared-caption');
      await _tap(tester, 'uploader-platform-captions-toggle');
      await revealVideoEnglishControl(
          tester, _key('clip-group-caption-platform'));
      await _tap(tester, 'clip-group-caption-platform');
      await tester.tap(find.text('Instagram Reels').last);
      await tester.pumpAndSettle();
      final platformField = _key('uploader-caption-INSTAGRAM_REELS');
      await revealVideoEnglishControl(tester, platformField);
      await tester.ensureVisible(platformField);
      await tester.enterText(platformField, customFull);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(
          tester.widget<TextField>(platformField).controller!.text, customFull);
      expect(tester.takeException(), isNull, reason: 'Platform leaf caption');
      await _capture(tester, '${mode.name}-platform-caption');

      await _tap(tester, 'clip-group-caption-platform');
      await tester.tap(find.text('Facebook Reels').last);
      await tester.pumpAndSettle();
      final partFields = find.byWidgetPredicate((widget) =>
          widget is TextField &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>)
              .value
              .startsWith('clip-group-platform-caption-'));
      expect(partFields, findsNWidgets(2));
      for (var part = 0; part < 2; part++) {
        await revealVideoEnglishControl(tester, partFields.at(part));
        await tester.enterText(
            partFields.at(part),
            mode.name.startsWith('th')
                ? 'แคปชั่นตอนที่ ${part + 1}'
                : 'Caption for part ${part + 1}');
      }
      await revealVideoEnglishControl(tester, _key('uploader-caption-field'));
      await tester.enterText(_key('uploader-caption-field'), '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await revealVideoEnglishControl(
          tester, _key('clip-group-caption-platform'));
      await _capture(tester, '${mode.name}-platform-categories');
      await revealVideoEnglishControl(tester, partFields.last);
      await _capture(tester, '${mode.name}-platform-parts');

      await _tap(tester, 'uploader-platform-captions-toggle');
      await revealVideoEnglishControl(tester, _key('uploader-caption-field'));
      await tester.enterText(_key('uploader-caption-field'), customFull);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _tap(tester, 'uploader-platform-captions-toggle');

      await _tap(tester, 'uploader-ai-settings-button');
      expect(_key('uploader-ai-settings-sheet'), findsOneWidget);
      await _capture(tester, '${mode.name}-ai-settings');
      await _tap(tester, 'uploader-ai-settings-close');
      expect(_key('uploader-ai-settings-sheet'), findsNothing);
      await revealVideoEnglishControl(tester, _key('uploader-caption-field'));
      expect(
          tester
              .widget<TextField>(_key('uploader-caption-field'))
              .controller!
              .text,
          customFull);
      expect(tester.state(find.byType(UploaderScreen)), same(state));
      expect(fixture.store.savedRequests, hasLength(writes));
      // The set's channels step comes first in the order; the header
      // reaches it, and the caption's Next then enters review.
      await goToUploaderStep(tester, 2);
      await _capture(tester, '${mode.name}-channels');
      await goToUploaderStep(tester, 1);
      await _tap(tester, 'uploader-wizard-next');
      expect(_key('clip-group-embedded-review'), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
      expect(_key('clip-group-review-next'), findsNothing);
      await _capture(tester, '${mode.name}-review');
      await _tap(tester, 'clip-group-mode-scheduled');
      await _capture(tester, '${mode.name}-schedules');
      await _tap(tester, 'clip-group-part-row-$_firstId');
      await revealVideoEnglishControl(
          tester, _key('clip-group-cover-$_firstId'));
      expect(_key('clip-group-preview-$_firstId'), findsOneWidget);
      await _capture(tester, '${mode.name}-clip-review');
      expect(
          fixture.store.drafts[_sourceId]!.caption, 'Retained backup caption');
      expect(fixture.apiWrites, 0);
      expect(tester.takeException(), isNull);
    });
  }
}
