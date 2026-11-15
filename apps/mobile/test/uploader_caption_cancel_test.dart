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
  final directory = Directory.systemTemp.createTempSync('caption-cancel-');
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
  final uploads = <CreateUploadRequest>[];
  final requests = <GenerateRealClipCaptionRequest>[];
  int quotaLoads = 0;

  Widget app({Locale locale = const Locale('th')}) {
    final video = _tempFile('clip.mp4', 512);
    return MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: UploaderScreen(
          loadCaptionQuota: () async {
            quotaLoads++;
            return const CaptionQuotaResult(
              plan: 'STARTER',
              quota: RealClipCaptionQuota(
                  limit: 50,
                  usedThisMonth: 12,
                  remainingThisMonth: 38,
                  addonRemaining: 0,
                  availableGenerations: 38),
            );
          },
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
            uploads.add(request);
            return UploadResult(
              id: 'upload-${uploads.length}',
              videoS3Key:
                  'uploads/owner-a/${uploads.length}/${request.fileName}',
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
        ),
      ),
    );
  }
}

Future<void> _openAiCard(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 1);
}

/// Taps generate and lets the flow reach its first network step.
Future<void> _startGenerating(WidgetTester tester) async {
  await generateCaption(tester, settle: false);
  await tester.pump(const Duration(milliseconds: 100));
  expect(find.byKey(_cancel), findsOneWidget);
}

Future<void> _tapCancel(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_cancel));
  await tester.tap(find.byKey(_cancel));
  await tester.pump();
}

String _caption(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(_captionField)).controller!.text;

String _generateLabel(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(
        of: find.byKey(_generate), matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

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
      'Cancel while AI writes closes the request, keeps the text and ignores a late answer',
      (tester) async {
    final fixture = _Fixture();
    final late = Completer<RealClipCaptionResult>();
    fixture.answers.add(late.future);
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _startGenerating(tester);
    expect(fixture.requests, hasLength(1));
    var closed = false;
    unawaited(fixture.requests.single.cancelSignal!.then((_) => closed = true));

    await _tapCancel(tester);
    expect(closed, isTrue, reason: 'Closing the request lets the server refund');
    expect(find.byKey(_cancel), findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-waiting-indicator')),
        findsNothing);
    expect(find.text(aiCaptionCancelledMessage), findsOneWidget);
    expect(_generateLabel(tester), 'สร้างแคปชั่น · 1 เครดิต');

    // The balance is read again only after the server has released it.
    final loadsAtCancel = fixture.quotaLoads;
    await tester.pump(const Duration(seconds: 1));
    expect(fixture.quotaLoads, loadsAtCancel);
    await tester.pump(aiCaptionCancelQuotaRefreshDelay);
    await tester.pumpAndSettle();
    expect(fixture.quotaLoads, loadsAtCancel + 1);

    late.complete(_result('คำตอบที่มาช้า'));
    await tester.pumpAndSettle();
    expect(_caption(tester), isEmpty);
    expect(find.text('คำตอบที่มาช้า'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel while the clip uploads never asks the AI', (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _startGenerating(tester);
    expect(fixture.uploads, isNotEmpty);
    expect(fixture.requests, isEmpty);

    await _tapCancel(tester);
    fixture.uploadGate!.complete();
    await tester.pump(aiCaptionCancelQuotaRefreshDelay);
    await tester.pumpAndSettle();
    expect(fixture.requests, isEmpty,
        reason: 'A cancelled caption must never start the paid request');
    expect(find.text(aiCaptionCancelledMessage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new caption after Cancel works and the old answer cannot replace it',
      (tester) async {
    final fixture = _Fixture();
    final stale = Completer<RealClipCaptionResult>();
    fixture.answers
      ..add(stale.future)
      ..add(Future.value(_result('แคปชั่นใหม่')));
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _startGenerating(tester);
    await _tapCancel(tester);

    await generateCaption(tester, settle: false);
    await tester.pump(aiCaptionCancelQuotaRefreshDelay);
    await tester.pumpAndSettle();
    expect(fixture.requests, hasLength(2));
    expect(_caption(tester), 'แคปชั่นใหม่');
    expect(find.text(aiCaptionCancelledMessage), findsNothing);

    stale.complete(_result('คำตอบเก่า'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นใหม่');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel is not offered once the answer has arrived',
      (tester) async {
    final fixture = _Fixture();
    fixture.answers.add(Future.value(
        _result('ตัวเลือกหนึ่ง', options: ['ตัวเลือกสอง'])));
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await generateCaption(tester, settle: false);
    await tester.pumpAndSettle();
    // Two choices open the preview: the credit is spent and the result kept.
    expect(find.text('ตัวเลือกสอง'), findsWidgets);
    expect(find.byKey(_cancel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving the screen mid-caption closes the request',
      (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _startGenerating(tester);
    var closed = false;
    unawaited(fixture.requests.single.cancelSignal!.then((_) => closed = true));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(closed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'another account signing in mid-caption closes the request and reads the new balance at once',
      (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await _startGenerating(tester);
    var closed = false;
    unawaited(fixture.requests.single.cancelSignal!.then((_) => closed = true));
    final loadsBefore = fixture.quotaLoads;

    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await tester.pump();
    await tester.pump();
    expect(closed, isTrue,
        reason: 'The old owner\'s answer would be discarded; it must not be charged');
    expect(fixture.quotaLoads, greaterThan(loadsBefore),
        reason: 'Only a seller Cancel waits for the refund before reading');
    expect(find.text(aiCaptionCancelledMessage), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (locale, cancel, message) in [
    (
      const Locale('en'),
      'Cancel',
      'Cancelled. Your text is unchanged — no credits used.'
    ),
    (
      const Locale('vi'),
      'Hủy',
      'Đã hủy. Nội dung không đổi — chưa dùng tín dụng.'
    ),
    (
      const Locale('tl'),
      'Kanselahin',
      'Kinansela na. Hindi nagbago ang teksto mo — walang nagamit na credit.'
    ),
  ]) {
    testWidgets('${locale.languageCode} shows Cancel and its note in its language',
        (tester) async {
      final fixture = _Fixture();
      await tester.pumpWidget(fixture.app(locale: locale));
      await _openAiCard(tester);
      await _startGenerating(tester);
      expect(
          find.descendant(of: find.byKey(_cancel), matching: find.text(cancel)),
          findsOneWidget);

      await _tapCancel(tester);
      await tester.pump(aiCaptionCancelQuotaRefreshDelay);
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
