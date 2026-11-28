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
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// While AI writes a caption the button alone names the stage, the status
// row under it says a short "please wait", and the bar above Next repeats
// the button's message.

const _generate = ValueKey('uploader-ai-generate-button');
const _cancel = ValueKey('uploader-ai-cancel-button');
const _indicator = ValueKey('uploader-ai-waiting-indicator');
const _summary = ValueKey('uploader-sticky-summary');
const _cancelSheet = ValueKey('uploader-ai-cancel-sheet');
const _cancelConfirm = ValueKey('uploader-ai-cancel-confirm');

final _thai = RegExp(r'[฀-๿]');

/// The expected copy for one interface language.
class _Copy {
  const _Copy({
    required this.preparingClip,
    required this.sending,
    required this.writing,
    required this.queue,
    required this.wait,
    required this.cancelling,
  });

  final String preparingClip;
  final String sending;
  final String writing;

  /// Past the mode's usual time, while the request still waits.
  final String queue;
  final String wait;
  final String cancelling;
}

const _copies = <String, _Copy>{
  'th': _Copy(
      preparingClip: 'กำลังเตรียมคลิปให้ AI',
      sending: 'กำลังส่งคลิปให้ AI',
      writing: 'AI กำลังเขียนแคปชั่น',
      queue: 'ตอนนี้มีคนใช้ AI เยอะ อาจรอนานกว่าปกติเล็กน้อย',
      wait: 'รอสักครู่',
      cancelling: 'กำลังยกเลิก...'),
  'en': _Copy(
      preparingClip: 'Preparing your clip for the AI',
      sending: 'Sending your clip to the AI',
      writing: 'AI is writing your caption',
      queue:
          'Many people are using AI right now, so this may take a little longer.',
      wait: 'Please wait a moment',
      cancelling: 'Cancelling...'),
  'vi': _Copy(
      preparingClip: 'Đang chuẩn bị video cho AI',
      sending: 'Đang gửi video đến AI',
      writing: 'AI đang viết chú thích',
      queue:
          'Hiện có nhiều người đang dùng AI nên có thể mất thêm chút thời gian.',
      wait: 'Vui lòng đợi một chút',
      cancelling: 'Đang hủy...'),
  'tl': _Copy(
      preparingClip: 'Inihahanda ang clip para sa AI',
      sending: 'Ipinapadala ang clip sa AI',
      writing: 'Sinusulat ng AI ang caption mo',
      queue: 'Maraming gumagamit ng AI ngayon, kaya baka medyo matagalan ito.',
      wait: 'Maghintay sandali',
      cancelling: 'Kinakansela...'),
};

RealClipCaptionResult _result(String caption) =>
    RealClipCaptionResult.fromJson({
      'caption': caption,
      'captionOptions': <String>[],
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
  final directory = Directory.systemTemp.createTempSync('caption-status-');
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

  /// What the server-side Cancel answers; a test may hold it open.
  Future<CaptionGenerationCancelResult> Function() onCancel = () async =>
      const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1);

  Widget app(String language) {
    final video = _tempFile('clip.mp4', 512);
    return MaterialApp(
      theme: AppTheme.light,
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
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
                  required expectedCredits}) =>
              onCancel(),
        ),
      ),
    );
  }
}

Future<void> _openCaptionStep(
    WidgetTester tester, _Fixture fixture, String language) async {
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app(language));
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 1);
}

Future<void> _startGenerating(WidgetTester tester) async {
  await generateCaption(tester, settle: false);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  expect(find.byKey(_cancel), findsOneWidget);
}

Future<void> _reachWritingStage(WidgetTester tester, _Fixture fixture) async {
  fixture.uploadGate!.complete();
  for (var i = 0; i < 10 && fixture.requests.isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(fixture.requests, hasLength(1));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

String _textsUnder(WidgetTester tester, Finder parent) => tester
    .widgetList<Text>(find.descendant(of: parent, matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

String _buttonLabel(WidgetTester tester) =>
    _textsUnder(tester, find.byKey(_generate));

String _barText(WidgetTester tester) => _textsUnder(tester, find.byKey(_summary));

/// Opens the price warning from the row's Cancel and confirms it.
Future<void> _confirmCancel(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_cancel));
  await tester.tap(find.byKey(_cancel));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.byKey(_cancelSheet), findsOneWidget);
  await tester.ensureVisible(find.byKey(_cancelConfirm));
  await tester.tap(find.byKey(_cancelConfirm));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// The status row is the Row that holds the waiting indicator.
String _rowText(WidgetTester tester) => _textsUnder(
    tester,
    find
        .ancestor(of: find.byKey(_indicator), matching: find.byType(Row))
        .first);

/// The row's message, without the Cancel label beside it.
String _rowMessage(WidgetTester tester) {
  final cancel = _textsUnder(tester, find.byKey(_cancel));
  final row = _rowText(tester);
  expect(row.endsWith(cancel), isTrue);
  return row.substring(0, row.length - cancel.length);
}

List<String> _allTexts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((text) => text.data ?? '')
    .toList();

void _expectNoThai(WidgetTester tester, String language) {
  for (final value in [
    _buttonLabel(tester),
    _barText(tester),
    _rowText(tester),
  ]) {
    expect(_thai.hasMatch(value), isFalse,
        reason: 'Thai leaked into the $language wait copy: "$value"');
  }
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

  for (final entry in _copies.entries) {
    final language = entry.key;
    final copy = entry.value;

    testWidgets(
        '[$language] preparing and writing: the button names the stage, the '
        'bar repeats it, the row only asks to wait', (tester) async {
      final fixture = _Fixture()..uploadGate = Completer<void>();
      await _openCaptionStep(tester, fixture, language);
      await _startGenerating(tester);

      // Preparing: the upload is held, so the clip is being prepared or sent.
      final preparing = _buttonLabel(tester);
      expect([copy.preparingClip, copy.sending], contains(preparing));
      expect(_barText(tester), preparing);
      expect(_rowMessage(tester), copy.wait);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_buttonLabel(tester), copy.sending);
      expect(_barText(tester), copy.sending);
      expect(_rowMessage(tester), copy.wait);
      if (language != 'th') _expectNoThai(tester, language);

      // Writing: all three agree, and nothing still says preparing/thinking.
      await _reachWritingStage(tester, fixture);
      expect(_buttonLabel(tester), copy.writing);
      expect(_barText(tester), copy.writing);
      expect(_rowMessage(tester), copy.wait);
      expect(find.byKey(_indicator), findsOneWidget);
      if (language == 'th') {
        for (final text in _allTexts(tester)) {
          expect(text.contains('กำลังเตรียม'), isFalse, reason: text);
          expect(text.contains('กำลังคิด'), isFalse, reason: text);
        }
      } else {
        _expectNoThai(tester, language);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        '[$language] past the usual time the button and bar say the AI is in '
        'demand until the time limit ends', (tester) async {
      final fixture = _Fixture()..uploadGate = Completer<void>();
      await _openCaptionStep(tester, fixture, language);
      await _startGenerating(tester);
      await _reachWritingStage(tester, fixture);
      expect(_buttonLabel(tester), copy.writing);
      // The request was sent within a second of the tap, so a full usual
      // time later Standard's usual time is over and the note shows instead.
      await tester.pump(aiCaptionUsualTime(captionTierStandard));
      expect(_buttonLabel(tester), copy.queue);
      expect(_barText(tester), copy.queue);
      expect(_rowMessage(tester), copy.wait);
      if (language != 'th') _expectNoThai(tester, language);

      await tester.pump(aiCaptionStandardTimeLimit);
      await tester.pumpAndSettle();
      expect(find.byKey(_indicator), findsNothing);
      expect(_allTexts(tester).where((text) => text.contains(copy.queue)),
          isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        '[$language] while a confirmed cancel waits for the server the bar '
        'says the same as the button', (tester) async {
      final fixture = _Fixture();
      final held = Completer<CaptionGenerationCancelResult>();
      fixture.onCancel = () => held.future;
      await _openCaptionStep(tester, fixture, language);
      await _startGenerating(tester);

      await _confirmCancel(tester);
      expect(_buttonLabel(tester), copy.cancelling);
      expect(_barText(tester), copy.cancelling);

      held.complete(const CaptionGenerationCancelResult(
          cancelled: true, chargedCredits: 1));
      await tester.pumpAndSettle();
      expect(_barText(tester), isNot(copy.cancelling));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('after Cancel the bar is back to editable and the row is gone',
      (tester) async {
    final fixture = _Fixture();
    await _openCaptionStep(tester, fixture, 'th');
    await _startGenerating(tester);
    expect(find.text('รอสักครู่'), findsOneWidget);

    await _confirmCancel(tester);
    await tester.pump(PostDeeMotion.stateChange + const Duration(milliseconds: 16));
    expect(_barText(tester), 'แคปชั่นแก้ไขได้');
    expect(find.byKey(_indicator), findsNothing);
    expect(find.text('รอสักครู่'), findsNothing);
    await tester.pump(aiCaptionCancelQuotaRefreshDelay);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('after the answer the bar is back to editable and the row is gone',
      (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _openCaptionStep(tester, fixture, 'th');
    await _startGenerating(tester);
    expect(find.text('รอสักครู่'), findsOneWidget);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    expect(_barText(tester), 'แคปชั่นแก้ไขได้');
    expect(find.byKey(_indicator), findsNothing);
    expect(find.text('รอสักครู่'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
