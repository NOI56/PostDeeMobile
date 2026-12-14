import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_card.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/ai_caption_wait_art.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _generate = ValueKey('uploader-ai-generate-button');
const _cancel = ValueKey('uploader-ai-cancel-button');
const _captionField = ValueKey('uploader-caption-field');
const _indicator = ValueKey('uploader-ai-waiting-indicator');
const _hint = 'เล่าเรื่องคลิปหรือสิ่งที่อยากบอกลูกค้า...';

Finder get _art => find.byKey(AiCaptionWaitOverlay.artKey);
Finder get _field => find.byKey(_captionField);

RealClipCaptionResult _result(String caption,
        {List<String> options = const []}) =>
    RealClipCaptionResult.fromJson({
      'caption': caption,
      'captionOptions': options,
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': caption,
      'source': {
        'videoS3Key': 'uploads/owner-a/clip.mp4',
        'mode': 'AUDIO_WITH_FRAMES',
        'selectedFrameCount': 1
      },
      'quota': {
        'limit': 50,
        'usedThisMonth': 13,
        'remainingThisMonth': 37,
        'addonRemaining': 0,
        'availableGenerations': 37,
        'requestedCredits': 1,
        'chargedCredits': 1
      },
    });

File _tempFile(String name, int size) {
  final directory = Directory.systemTemp.createTempSync('caption-wait-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  return File('${directory.path}/$name')
    ..writeAsBytesSync(List.filled(size, 3));
}

class _Fixture {
  /// Each generate call takes the next answer; an empty queue never answers.
  final answers = Queue<Future<RealClipCaptionResult>>();
  Completer<void>? uploadGate;
  final requests = <GenerateRealClipCaptionRequest>[];
  var uploads = 0;

  Widget app({bool reducedMotion = false}) {
    final video = _tempFile('clip.mp4', 512);
    return MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: Scaffold(
        body: UploaderScreen(
          loadCaptionQuota: () async => const CaptionQuotaResult(
            plan: 'STARTER',
            quota: RealClipCaptionQuota(
                limit: 50,
                usedThisMonth: 12,
                remainingThisMonth: 38,
                addonRemaining: 0,
                availableGenerations: 38),
            perGenerationPricing: true,
          ),
          draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          initialVideoPath: video.path,
          initialVideoName: 'clip.mp4',
          initialVideoSizeBytes: 512,
          initialVideoWidth: 1080,
          initialVideoHeight: 1920,
          loadSocialConnections: () async => const [],
          enableRevenueCatBilling: false,
          loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a',
              plan: 'STARTER',
              status: 'ACTIVE',
              canUseAiCaptions: true,
              canSchedule: true,
              canUseAnalytics: false),
          extractFrames: (_, {int maxFrames = aiCaptionMaxFrames}) async =>
              [_tempFile('frame_1.jpg', 64)],
          createUpload: (request) async {
            uploads++;
            return UploadResult(
              id: 'upload-$uploads',
              videoS3Key: 'uploads/owner-a/$uploads/${request.fileName}',
              storageProvider: 'mock',
            );
          },
          uploadVideoFile: (_, __) async {
            final gate = uploadGate;
            if (gate != null) await gate.future;
          },
          generateRealClipCaption: (request) {
            requests.add(request);
            return answers.isEmpty
                ? Completer<RealClipCaptionResult>().future
                : answers.removeFirst();
          },
          cancelRealClipCaption: (_,
                  {required requestSent,
                  required captionTier,
                  required expectedCredits}) async =>
              const CaptionGenerationCancelResult(
                  cancelled: true, chargedCredits: 0),
        ),
      ),
    );
  }
}

Future<void> _openCaptionStep(WidgetTester tester, _Fixture fixture,
    {bool reducedMotion = false}) async {
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app(reducedMotion: reducedMotion));
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 1);
}

/// Taps generate and gives the overlay its first measured frame.
Future<void> _startGenerating(WidgetTester tester) async {
  await generateCaption(tester, settle: false);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  expect(find.byKey(_cancel), findsOneWidget);
}

InputDecoration _decoration(WidgetTester tester) =>
    tester.widget<TextField>(_field).decoration!;

Widget _indicatorWidget(WidgetTester tester) => tester.widget(find.byKey(_indicator));

AiCaptionWaitStage _stage(WidgetTester tester) =>
    tester.widget<AiCaptionWaitArt>(_art).stage;

PostDeeGradientButton _button(WidgetTester tester) =>
    tester.widget<PostDeeGradientButton>(find.byKey(_generate));

Color? _buttonColor(WidgetTester tester) => (tester
        .widget<DecoratedBox>(find
            .descendant(of: find.byKey(_generate), matching: find.byType(DecoratedBox))
            .first)
        .decoration as BoxDecoration)
    .color;

String _buttonLabel(WidgetTester tester) => tester
    .widgetList<Text>(
        find.descendant(of: find.byKey(_generate), matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

Future<void> _pumpExit(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(PostDeeMotion.stateChange + const Duration(milliseconds: 16));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'an empty caption field shows the wait art on its text rows without '
      'changing size', (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    await _openCaptionStep(tester, fixture);
    await tester.ensureVisible(_field);
    await tester.pumpAndSettle();
    final sizeBefore = tester.getSize(_field);
    expect(_decoration(tester).hintText, _hint);
    expect(_art, findsNothing);

    await _startGenerating(tester);
    expect(_art, findsOneWidget);
    expect(find.descendant(of: _field, matching: _art), findsNothing,
        reason: 'The art sits over the field, not inside it');
    expect(tester.getSize(_field), sizeBefore);
    expect(_decoration(tester).hintText, isNull);
    expect(find.text(_hint), findsNothing);
    expect(_decoration(tester).floatingLabelBehavior,
        FloatingLabelBehavior.always);

    // Aligned with where the field's first text line starts.
    final editable =
        find.descendant(of: _field, matching: find.byType(EditableText));
    expect(tester.getTopLeft(_art), tester.getTopLeft(editable));
    expect(tester.getSize(_art).width, tester.getSize(editable).width);

    // One indicator, and it stands still beside the moving art.
    expect(find.byKey(_indicator), findsOneWidget);
    final icon = _indicatorWidget(tester) as Icon;
    expect(icon.icon, Icons.edit_note_rounded);
    expect(icon.color, AppTheme.textSecondary);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('รอสักครู่'), findsOneWidget);

    // The busy button: mint with its progress label and no icon. The upload
    // is held, so the clip is being sent; the art still shows preparing.
    await tester.pump(const Duration(milliseconds: 300));
    expect(_button(tester).busy, isTrue);
    expect(_button(tester).onPressed, isNull);
    expect(_buttonColor(tester), AppTheme.mint);
    expect(_buttonLabel(tester), 'กำลังส่งคลิปให้ AI');
    expect(_stage(tester), AiCaptionWaitStage.preparing);
    expect(
        find.descendant(
            of: find.byKey(_generate), matching: find.byType(Icon)),
        findsNothing);
    final label = tester.widget<Text>(find.descendant(
        of: find.byKey(_generate), matching: find.byType(Text)));
    expect(label.style?.color, AppTheme.accentCyanInk);

    // A tap on the art still reaches the field.
    await tester.tap(_art, warnIfMissed: false);
    await tester.pump();
    expect(
        tester.state<EditableTextState>(editable).widget.focusNode.hasFocus,
        isTrue);
    expect(tester.getSize(_field), sizeBefore);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the art follows the flow: preparing, then writing',
      (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    await _openCaptionStep(tester, fixture);
    await _startGenerating(tester);
    expect(_stage(tester), AiCaptionWaitStage.preparing);
    expect(fixture.requests, isEmpty);

    fixture.uploadGate!.complete();
    for (var i = 0; i < 10 && fixture.requests.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.requests, hasLength(1));
    await tester.pump();
    expect(_stage(tester), AiCaptionWaitStage.writing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_buttonLabel(tester), 'AI กำลังเขียนแคปชั่น');
    expect(find.byKey(_indicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a field that already has text keeps today\'s spinner',
      (tester) async {
    final fixture = _Fixture();
    await _openCaptionStep(tester, fixture);
    await tester.enterText(_field, 'ข้อความของร้าน');
    await tester.pumpAndSettle();
    await _startGenerating(tester);
    expect(find.byType(AiCaptionWaitArt), findsNothing);
    expect(_decoration(tester).hintText, _hint);
    expect(find.byKey(_indicator), findsOneWidget);
    expect(_indicatorWidget(tester), isA<CircularProgressIndicator>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing during the wait hands it back to the spinner',
      (tester) async {
    final fixture = _Fixture();
    await _openCaptionStep(tester, fixture);
    await _startGenerating(tester);
    expect(_art, findsOneWidget);

    await tester.enterText(_field, 'เขียนเอง');
    await _pumpExit(tester);
    expect(find.byType(AiCaptionWaitArt), findsNothing);
    expect(find.byKey(_indicator), findsOneWidget);
    expect(_indicatorWidget(tester), isA<CircularProgressIndicator>());
    expect(_decoration(tester).hintText, _hint);
    expect(find.byKey(_cancel), findsOneWidget,
        reason: 'The caption keeps running');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel removes the art and restores the idle button and hint',
      (tester) async {
    final fixture = _Fixture();
    await _openCaptionStep(tester, fixture);
    await _startGenerating(tester);
    expect(_art, findsOneWidget);

    await tester.ensureVisible(find.byKey(_cancel));
    await tester.tap(find.byKey(_cancel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('uploader-ai-cancel-confirm')));
    await _pumpExit(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AiCaptionWaitArt), findsNothing);
    expect(find.byKey(_indicator), findsNothing);
    expect(_decoration(tester).hintText, _hint);
    expect(_decoration(tester).floatingLabelBehavior, isNull);
    expect(_button(tester).busy, isFalse);
    expect(_button(tester).onPressed, isNotNull);
    expect(_buttonColor(tester), AppTheme.actionBackground);
    expect(_buttonLabel(tester), 'สร้างแคปชั่น · 1 เครดิต');
    expect(find.text(aiCaptionCancelledMessage), findsOneWidget);
    await tester.pump(aiCaptionCancelQuotaRefreshDelay);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the art is gone before the choice sheet shows',
      (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _openCaptionStep(tester, fixture);
    await _startGenerating(tester);
    expect(_art, findsOneWidget);

    answer.complete(_result('ตัวเลือกหนึ่ง', options: ['ตัวเลือกสอง']));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_indicator), findsNothing);
    await tester.pump(PostDeeMotion.stateExit + const Duration(milliseconds: 16));
    expect(find.byType(AiCaptionWaitArt), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('ตัวเลือกสอง'), findsWidgets);
    expect(find.byType(AiCaptionWaitArt), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without motion the art is four still lines beside the hourglass',
      (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    await _openCaptionStep(tester, fixture, reducedMotion: true);
    await _startGenerating(tester);
    expect(_art, findsOneWidget);
    final painter = tester
        .widget<CustomPaint>(find.byKey(AiCaptionWaitArt.linesKey))
        .painter! as AiCaptionWaitPainter;
    expect(painter.frame, AiCaptionWaitFrame.still);
    expect(find.byKey(AiCaptionWaitArt.clipKey), findsNothing);
    final icon = _indicatorWidget(tester) as Icon;
    expect(icon.icon, Icons.hourglass_empty);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_buttonColor(tester), AppTheme.mint);
    expect(tester.takeException(), isNull);
  });

  group('per-channel captions (main field hidden)', () {
    const tiktokBox = ValueKey('uploader-caption-TIKTOK');

    /// Turns separate captions on, has AI write TikTok, and waits for the
    /// wait to show.
    Future<void> startForTikTok(WidgetTester tester, _Fixture fixture) async {
      await _openCaptionStep(tester, fixture);
      final toggle =
          find.byKey(const ValueKey('uploader-platform-captions-toggle'));
      await revealCaptionControl(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(_field, findsNothing);

      final target = find.byKey(const ValueKey('ai-caption-target-TIKTOK'));
      await revealCaptionControl(tester, target);
      await tester.tap(target);
      await tester.pumpAndSettle();
      await generateCaption(tester, settle: false);
      for (var i = 0; i < 20 && find.byKey(_indicator).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await _pumpExit(tester);
      expect(find.byKey(_cancel), findsOneWidget);
    }

    testWidgets(
        'the box of the channel AI writes shows the art (owner pick '
        '2026-12-14), beside a still status mark', (tester) async {
      final fixture = _Fixture();
      await startForTikTok(tester, fixture);
      await tester.ensureVisible(find.byKey(tiktokBox));
      await _pumpExit(tester);
      expect(_art, findsOneWidget);
      final editable = find.descendant(
          of: find.byKey(tiktokBox), matching: find.byType(EditableText));
      expect(tester.getTopLeft(_art), tester.getTopLeft(editable));
      expect(tester.widget<EditableText>(editable).style.color!.a, 0,
          reason: 'The box\'s own text steps aside while the art plays');
      // One moving indicator at a time.
      final icon = _indicatorWidget(tester) as Icon;
      expect(icon.icon, Icons.edit_note_rounded);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a box AI is not writing has no art, so the spinner moves instead',
        (tester) async {
      final fixture = _Fixture();
      await startForTikTok(tester, fixture);
      expect(_art, findsOneWidget);
      await selectCaptionPlatform(tester, SocialPlatform.instagramReels);
      await _pumpExit(tester);
      expect(find.byType(AiCaptionWaitArt), findsNothing);
      expect(_indicatorWidget(tester), isA<CircularProgressIndicator>());
      expect(find.byKey(_cancel), findsOneWidget,
          reason: 'The caption keeps running');
      expect(tester.takeException(), isNull);
    });
  });
}
