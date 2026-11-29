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
import 'package:postdee_mobile/features/captions/caption_tier_store.dart';
import 'package:postdee_mobile/features/shared/postdee_card.dart';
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
const _sheet = ValueKey('uploader-ai-cancel-sheet');
const _keepWaiting = ValueKey('uploader-ai-cancel-keep-waiting');
const _confirm = ValueKey('uploader-ai-cancel-confirm');
const _chargedNote = 'ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป 1 เครดิต';
const _neutralNote = 'ยกเลิกแล้ว ข้อความเดิมยังอยู่';
const _sheetBody =
    'AI ยังเขียนแคปชั่นไม่เสร็จ ถ้ายกเลิก คุณจะไม่ได้แคปชั่นนี้ และไม่ได้เครดิตคืน';
final _idShape = RegExp(r'^[A-Za-z0-9_-]{16,64}$');
const _genericFailure = 'AI เขียนแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง';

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

typedef _CancelCall = ({String id, bool requestSent, String tier, int credits});

class _MemoryTierStore implements CaptionTierStore {
  _MemoryTierStore(this.tier);
  String tier;
  @override
  Future<String> load(String ownerUserId) async => tier;
  @override
  Future<void> save(String ownerUserId, String tier) async => this.tier = tier;
}

class _Fixture {
  _Fixture({this.smart = false});

  /// Starts with the Smart mode (2 credits) remembered for the account.
  final bool smart;

  /// Each generate call takes the next answer; an empty queue never answers.
  final answers = Queue<Future<RealClipCaptionResult>>();
  Completer<void>? uploadGate;
  final uploads = <CreateUploadRequest>[];
  final requests = <GenerateRealClipCaptionRequest>[];
  int quotaLoads = 0;

  /// Every server-side Cancel, in order.
  final cancelCalls = <_CancelCall>[];

  /// What the server-side Cancel answers; a test may hold it open or throw.
  Future<CaptionGenerationCancelResult> Function(String id) onCancel =
      (_) async => const CaptionGenerationCancelResult(
          cancelled: true, chargedCredits: 1);

  final textScale = ValueNotifier<double>(1);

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
      builder: (context, child) => ValueListenableBuilder<double>(
        valueListenable: textScale,
        builder: (context, scale, _) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
      home: Scaffold(
        body: UploaderScreen(
          loadCaptionQuota: () async {
            quotaLoads++;
            return CaptionQuotaResult(
              plan: 'STARTER',
              smartTierEnabled: smart,
              quota: const RealClipCaptionQuota(
                  limit: 50,
                  usedThisMonth: 12,
                  remainingThisMonth: 38,
                  addonRemaining: 0,
                  availableGenerations: 38),
            );
          },
          captionTierStore:
              _MemoryTierStore(smart ? captionTierSmart : captionTierStandard),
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
          cancelRealClipCaption: (id,
              {required requestSent,
              required captionTier,
              required expectedCredits}) {
            cancelCalls.add((
              id: id,
              requestSent: requestSent,
              tier: captionTier,
              credits: expectedCredits
            ));
            return onCancel(id);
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

/// The wait keeps animating, so sheets are given time instead of settling.
Future<void> _pumpSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _openCancelSheet(WidgetTester tester) async {
  await _tapCancel(tester);
  await _pumpSheet(tester);
  expect(find.byKey(_sheet), findsOneWidget);
}

Future<void> _confirmCancel(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_confirm));
  await tester.tap(find.byKey(_confirm));
  await _pumpSheet(tester);
}

String _caption(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(_captionField)).controller!.text;

String _generateLabel(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(
        of: find.byKey(_generate), matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

String _buttonText(WidgetTester tester, Key key) => tester
    .widgetList<Text>(
        find.descendant(of: find.byKey(key), matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .join();

/// Starts a generation that has reached the paid request and returns it.
Future<GenerateRealClipCaptionRequest> _writing(
    WidgetTester tester, _Fixture fixture,
    {Locale locale = const Locale('th')}) async {
  await tester.pumpWidget(fixture.app(locale: locale));
  await _openAiCard(tester);
  await _startGenerating(tester);
  expect(fixture.requests, hasLength(1));
  return fixture.requests.single;
}

/// Starts a generation held while the clip uploads (the paid request unsent).
Future<void> _uploading(WidgetTester tester, _Fixture fixture,
    {Locale locale = const Locale('th')}) async {
  await tester.pumpWidget(fixture.app(locale: locale));
  await _openAiCard(tester);
  await _startGenerating(tester);
  expect(fixture.uploads, isNotEmpty);
  expect(fixture.requests, isEmpty);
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
      'Cancel while the clip uploads warns too, and keep waiting lets the '
      'caption finish', (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    fixture.answers.add(Future.value(_result('แคปชั่นจาก AI')));
    await _uploading(tester, fixture);

    await _openCancelSheet(tester);
    expect(find.text('ยกเลิกตอนนี้จะเสีย 1 เครดิต'), findsOneWidget);
    expect(find.text(_sheetBody), findsOneWidget);
    expect(_buttonText(tester, _confirm), 'ยกเลิก เสีย 1 เครดิต');
    await tester.tap(find.byKey(_keepWaiting));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(_cancel), findsOneWidget);

    fixture.uploadGate!.complete();
    await tester.pumpAndSettle();
    expect(fixture.requests, hasLength(1));
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(fixture.cancelCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'confirming while the clip uploads never sends the paid request and '
      'charges through the cancel call', (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = (_) => held.future;
    await _uploading(tester, fixture);

    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    expect(fixture.cancelCalls, hasLength(1));
    final call = fixture.cancelCalls.single;
    expect(call.requestSent, isFalse);
    expect(call.tier, captionTierStandard);
    expect(call.credits, 1);
    expect(call.id, matches(_idShape));
    // Busy until the server answers, with nothing else to tap.
    expect(_generateLabel(tester), 'กำลังยกเลิก...');
    expect(find.byKey(_cancel), findsNothing);
    expect(
        tester.widget<PostDeeGradientButton>(find.byKey(_generate)).onPressed,
        isNull);

    fixture.uploadGate!.complete();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.requests, isEmpty,
        reason: 'A cancelled caption must never start the paid request');
    expect(_generateLabel(tester), 'กำลังยกเลิก...');

    final loadsBefore = fixture.quotaLoads;
    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await tester.pump();
    await tester.pump();
    expect(find.text(_chargedNote), findsOneWidget);
    expect(fixture.quotaLoads, greaterThan(loadsBefore),
        reason: 'The server has already settled, so there is nothing to wait for');
    expect(_generateLabel(tester), 'สร้างแคปชั่น · 1 เครดิต');
    await tester.pumpAndSettle();
    expect(fixture.requests, isEmpty);
    expect(fixture.cancelCalls, hasLength(1));
    expect(find.text(_chargedNote), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a cancel while uploading that the server did not charge says so',
      (tester) async {
    final fixture = _Fixture()
      ..uploadGate = Completer<void>()
      ..onCancel = (_) async => const CaptionGenerationCancelResult(
          cancelled: true, chargedCredits: 0);
    await _uploading(tester, fixture);

    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    expect(find.text(aiCaptionCancelledMessage), findsOneWidget);
    fixture.uploadGate!.complete();
    await tester.pumpAndSettle();
    expect(fixture.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final (name, answer) in [
    (
      'a failed cancel call',
      () => Future<CaptionGenerationCancelResult>.error(
          const SocketException('offline'))
    ),
    (
      'nothing to cancel',
      () async => const CaptionGenerationCancelResult(cancelled: false)
    ),
  ]) {
    testWidgets('$name while uploading shows the neutral note', (tester) async {
      final fixture = _Fixture()
        ..uploadGate = Completer<void>()
        ..onCancel = (_) => answer();
      await _uploading(tester, fixture);

      await _openCancelSheet(tester);
      await _confirmCancel(tester);
      expect(find.text(_neutralNote), findsOneWidget);
      expect(find.text(aiCaptionCancelledMessage), findsNothing);
      expect(find.text(_chargedNote), findsNothing);
      expect(find.byKey(_cancel), findsNothing);

      final loadsAtCancel = fixture.quotaLoads;
      fixture.uploadGate!.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(fixture.quotaLoads, loadsAtCancel,
          reason: 'The outcome is not known yet, so the read waits');
      await tester.pump(aiCaptionCancelQuotaRefreshDelay);
      await tester.pumpAndSettle();
      expect(fixture.quotaLoads, loadsAtCancel + 1);
      expect(fixture.requests, isEmpty);
      expect(find.text(_neutralNote), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'a paid request that goes out while the warning is open is cancelled as '
      'sent', (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = (_) => held.future;
    await _uploading(tester, fixture);

    await _openCancelSheet(tester);
    fixture.uploadGate!.complete();
    for (var i = 0; i < 10 && fixture.requests.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fixture.requests, hasLength(1));
    expect(find.byKey(_sheet), findsOneWidget,
        reason: 'The caption is still running, so the question stays open');
    final request = fixture.requests.single;
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _confirmCancel(tester);
    expect(fixture.cancelCalls, hasLength(1));
    expect(fixture.cancelCalls.single.requestSent, isTrue);
    expect(fixture.cancelCalls.single.id, request.clientRequestId);
    expect(closed, isFalse);
    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await tester.pump();
    await tester.pump();
    expect(closed, isTrue);
    expect(find.text(_chargedNote), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'another account signing in while the warning is open during the upload '
      'closes it with no cancel call', (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    await _uploading(tester, fixture);

    await _openCancelSheet(tester);
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    fixture.uploadGate!.complete();
    await tester.pumpAndSettle();
    expect(fixture.cancelCalls, isEmpty);
    expect(fixture.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an upload that fails while the warning is open closes it with no charge',
      (tester) async {
    final fixture = _Fixture()..uploadGate = Completer<void>();
    await _uploading(tester, fixture);

    await _openCancelSheet(tester);
    fixture.uploadGate!.completeError(const SocketException('offline'));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    await tester.pumpAndSettle();
    expect(fixture.cancelCalls, isEmpty);
    expect(fixture.requests, isEmpty);
    expect(find.byKey(_cancel), findsNothing);
    expect(find.text(_chargedNote), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Cancel while AI writes warns with the price and keeps the request open',
      (tester) async {
    final fixture = _Fixture();
    final request = await _writing(tester, fixture);
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _openCancelSheet(tester);
    expect(find.text('ยกเลิกตอนนี้จะเสีย 1 เครดิต'), findsOneWidget);
    expect(find.text(_sheetBody), findsOneWidget);
    expect(_buttonText(tester, _keepWaiting), 'รอ AI ต่อ');
    expect(_buttonText(tester, _confirm), 'ยกเลิก เสีย 1 เครดิต');
    // The safe choice is the filled one.
    expect(
        find.descendant(
            of: find.byKey(_sheet), matching: find.byType(FilledButton)),
        findsOneWidget);
    expect(
        find.ancestor(
            of: find.text('รอ AI ต่อ'), matching: find.byType(FilledButton)),
        findsOneWidget);
    expect(closed, isFalse);
    expect(fixture.cancelCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keep waiting closes the sheet and the answer still lands',
      (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    final request = await _writing(tester, fixture);
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _openCancelSheet(tester);
    await tester.tap(find.byKey(_keepWaiting));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(_cancel), findsOneWidget);
    expect(_generateLabel(tester), 'AI กำลังเขียนแคปชั่น');
    expect(closed, isFalse);
    expect(fixture.cancelCalls, isEmpty);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(find.text(aiCaptionCancelledMessage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dismissing the sheet by back keeps waiting', (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    final request = await _writing(tester, fixture);
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _openCancelSheet(tester);
    await tester.binding.handlePopRoute();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(_cancel), findsOneWidget);

    // The barrier dismisses it the same way.
    await _openCancelSheet(tester);
    await tester.tapAt(const Offset(10, 10));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(_cancel), findsOneWidget);
    expect(closed, isFalse);
    expect(fixture.cancelCalls, isEmpty);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a confirmed Cancel names the generation, closes the request only after '
      'the server answered and shows the credit used', (tester) async {
    final fixture = _Fixture();
    final late = Completer<RealClipCaptionResult>();
    fixture.answers
      ..add(late.future)
      ..add(Future.value(_result('แคปชั่นใหม่')));
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = (_) => held.future;
    await tester.pumpWidget(fixture.app());
    await _openAiCard(tester);
    await tester.enterText(find.byKey(_captionField), 'ข้อความของร้าน');
    await tester.pumpAndSettle();
    await _startGenerating(tester);
    final request = fixture.requests.single;
    final id = request.clientRequestId;
    expect(id, isNotNull);
    expect(id, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
    expect(request.toJson()['clientRequestId'], id);
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(fixture.cancelCalls,
        [(id: id!, requestSent: true, tier: captionTierStandard, credits: 1)]);
    // A close that reached the server first would be refunded instead.
    expect(closed, isFalse);
    expect(find.byKey(_cancel), findsNothing);
    expect(_generateLabel(tester), 'กำลังยกเลิก...');

    final loadsBefore = fixture.quotaLoads;
    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await tester.pump();
    await tester.pump();
    expect(closed, isTrue);
    expect(find.text(_chargedNote), findsOneWidget);
    expect(find.text(aiCaptionCancelledMessage), findsNothing);
    expect(fixture.quotaLoads, greaterThan(loadsBefore),
        reason: 'The server has already settled, so there is nothing to wait for');
    expect(_caption(tester), 'ข้อความของร้าน');
    expect(find.byKey(_cancel), findsNothing);
    expect(_generateLabel(tester), 'สร้างแคปชั่น · 1 เครดิต');

    late.complete(_result('คำตอบที่มาช้า'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'ข้อความของร้าน');
    expect(find.text('คำตอบที่มาช้า'), findsNothing);

    await generateCaption(tester, settle: false);
    await tester.pumpAndSettle();
    expect(fixture.requests, hasLength(2));
    expect(fixture.requests.last.clientRequestId, isNotNull);
    expect(fixture.requests.last.clientRequestId, isNot(id));
    expect(fixture.cancelCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a confirmed Cancel that kept nothing shows the free note',
      (tester) async {
    final fixture = _Fixture()
      ..onCancel = (_) async => const CaptionGenerationCancelResult(
          cancelled: true, chargedCredits: 0);
    final request = await _writing(tester, fixture);
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    expect(closed, isTrue);
    expect(find.text(aiCaptionCancelledMessage), findsOneWidget);
    expect(find.text(_chargedNote), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'when the server had nothing to cancel the app keeps waiting for the answer',
      (tester) async {
    final fixture = _Fixture()
      ..onCancel =
          (_) async => const CaptionGenerationCancelResult(cancelled: false);
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    final request = await _writing(tester, fixture);
    var closed = false;
    unawaited(request.cancelSignal!.then((_) => closed = true));

    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    expect(fixture.cancelCalls, hasLength(1));
    expect(closed, isFalse);
    expect(find.byKey(_cancel), findsOneWidget);
    expect(_generateLabel(tester), 'AI กำลังเขียนแคปชั่น');
    expect(find.text(aiCaptionCancelledMessage), findsNothing);
    expect(find.text(_chargedNote), findsNothing);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(find.text(aiCaptionCancelledMessage), findsNothing);
    expect(find.text(_chargedNote), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (name, error) in [
    (
      'an older server without the cancel route',
      const ApiException('Not found', statusCode: 404, code: 'NOT_FOUND')
    ),
    ('a lost connection', const SocketException('offline')),
  ]) {
    testWidgets('$name closes the request and shows the neutral note',
        (tester) async {
      final fixture = _Fixture()..onCancel = (_) => Future.error(error);
      final late = Completer<RealClipCaptionResult>();
      fixture.answers.add(late.future);
      final request = await _writing(tester, fixture);
      var closed = false;
      unawaited(request.cancelSignal!.then((_) => closed = true));

      await _openCancelSheet(tester);
      await _confirmCancel(tester);
      expect(fixture.cancelCalls, hasLength(1));
      expect(fixture.cancelCalls.single.requestSent, isTrue);
      expect(closed, isTrue);
      expect(find.text(_neutralNote), findsOneWidget);
      expect(find.text(aiCaptionCancelledMessage), findsNothing,
          reason: 'The server did not say nothing was charged');
      expect(find.byKey(_cancel), findsNothing);

      final loadsAtCancel = fixture.quotaLoads;
      await tester.pump(const Duration(seconds: 1));
      expect(fixture.quotaLoads, loadsAtCancel,
          reason: 'The refund follows the closed connection');
      await tester.pump(aiCaptionCancelQuotaRefreshDelay);
      await tester.pumpAndSettle();
      expect(fixture.quotaLoads, loadsAtCancel + 1);

      late.complete(_result('คำตอบที่มาช้า'));
      await tester.pumpAndSettle();
      expect(_caption(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an answer that arrives while the sheet is open closes it',
      (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _writing(tester, fixture);

    await _openCancelSheet(tester);
    answer.complete(_result('แคปชั่นจาก AI'));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(fixture.cancelCalls, isEmpty);
    expect(find.byKey(_cancel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an answer with choices while the sheet is open shows the choices',
      (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _writing(tester, fixture);

    await _openCancelSheet(tester);
    answer.complete(_result('ตัวเลือกหนึ่ง', options: ['ตัวเลือกสอง']));
    await tester.pumpAndSettle();
    expect(find.byKey(_sheet), findsNothing);
    expect(find.text('ตัวเลือกสอง'), findsWidgets);
    expect(fixture.cancelCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the request ending as cancelled before the cancel answer shows only the '
      'credit note', (tester) async {
    final fixture = _Fixture();
    final original = Completer<RealClipCaptionResult>();
    fixture.answers.add(original.future);
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = (_) => held.future;
    await _writing(tester, fixture);

    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    original.completeError(const ApiException('Caption generation was cancelled.',
        statusCode: 409, code: 'CAPTION_GENERATION_CANCELLED'));
    await tester.pump();
    await tester.pump();
    expect(find.text(_genericFailure), findsNothing);
    expect(find.text('Caption generation was cancelled.'), findsNothing);

    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await tester.pump();
    await tester.pump();
    expect(find.text(_chargedNote), findsOneWidget);
    expect(find.text(_genericFailure), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text(_chargedNote), findsOneWidget);
    expect(find.byKey(_cancel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Smart warns about and reports its own two credits',
      (tester) async {
    final fixture = _Fixture(smart: true)
      ..onCancel = (_) async => const CaptionGenerationCancelResult(
          cancelled: true, chargedCredits: 2);
    final request = await _writing(tester, fixture);
    expect(request.captionTier, captionTierSmart);

    await _openCancelSheet(tester);
    expect(find.text('ยกเลิกตอนนี้จะเสีย 2 เครดิต'), findsOneWidget);
    expect(_buttonText(tester, _confirm), 'ยกเลิก เสีย 2 เครดิต');
    await _confirmCancel(tester);
    expect(fixture.cancelCalls.single.tier, captionTierSmart);
    expect(fixture.cancelCalls.single.credits, 2);
    expect(find.text('ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป 2 เครดิต'),
        findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.45, 2.0]) {
    testWidgets('the warning fits 360 dp at ${scale}x text', (tester) async {
      final fixture = _Fixture();
      await _writing(tester, fixture);
      await _openCancelSheet(tester);
      await tester.binding.setSurfaceSize(const Size(360, 780));
      fixture.textScale.value = scale;
      await _pumpSheet(tester);
      expect(tester.takeException(), isNull);
      for (final key in [_keepWaiting, _confirm]) {
        await tester.ensureVisible(find.byKey(key));
        await tester.pump();
        final box = tester.getRect(find.byKey(key)).inflate(0.5);
        final label = tester.getRect(find
            .descendant(of: find.byKey(key), matching: find.byType(Text))
            .first);
        expect(box.contains(label.topLeft) && box.contains(label.bottomRight),
            isTrue,
            reason: 'The whole label stays inside its button: $label in $box');
      }
      await _confirmCancel(tester);
      expect(fixture.cancelCalls, hasLength(1));
      expect(find.text(_chargedNote), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a new caption after Cancel works and the old answer cannot replace it',
      (tester) async {
    final fixture = _Fixture();
    final stale = Completer<RealClipCaptionResult>();
    fixture.answers
      ..add(stale.future)
      ..add(Future.value(_result('แคปชั่นใหม่')));
    await _writing(tester, fixture);
    await _openCancelSheet(tester);
    await _confirmCancel(tester);
    expect(find.text(_chargedNote), findsOneWidget);

    await generateCaption(tester, settle: false);
    await tester.pump(aiCaptionCancelQuotaRefreshDelay);
    await tester.pumpAndSettle();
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

  for (final sheetOpen in [false, true]) {
    final during = sheetOpen ? ' with the warning open' : '';
    testWidgets('leaving the screen mid-caption$during closes the request',
        (tester) async {
      final fixture = _Fixture();
      final request = await _writing(tester, fixture);
      var closed = false;
      unawaited(request.cancelSignal!.then((_) => closed = true));
      if (sheetOpen) await _openCancelSheet(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump();
      expect(closed, isTrue);
      expect(fixture.cancelCalls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'another account signing in mid-caption$during closes the request and '
        'reads the new balance at once', (tester) async {
      final fixture = _Fixture();
      final request = await _writing(tester, fixture);
      var closed = false;
      unawaited(request.cancelSignal!.then((_) => closed = true));
      if (sheetOpen) await _openCancelSheet(tester);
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
      expect(find.byKey(_sheet), findsNothing);
      expect(fixture.cancelCalls, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (locale, cancel, free, neutral) in [
    (
      const Locale('en'),
      'Cancel',
      'Cancelled. Your text is unchanged — no credits used.',
      'Cancelled. Your text is unchanged.'
    ),
    (
      const Locale('vi'),
      'Hủy',
      'Đã hủy. Chú thích cũ vẫn giữ nguyên, chưa bị trừ lượt.',
      'Đã hủy. Chú thích cũ vẫn giữ nguyên.'
    ),
    (
      const Locale('tl'),
      'Kanselahin',
      'Kinansela na. Hindi nagbago ang teksto mo — walang nagamit na credit.',
      'Kinansela na. Hindi nagbago ang teksto mo.'
    ),
  ]) {
    for (final charged in [true, false]) {
      testWidgets(
          '${locale.languageCode} shows Cancel and its '
          '${charged ? 'free' : 'neutral'} note in its language',
          (tester) async {
        final fixture = _Fixture()
          ..uploadGate = Completer<void>()
          ..onCancel = (_) async => charged
              ? const CaptionGenerationCancelResult(
                  cancelled: true, chargedCredits: 0)
              : throw const SocketException('offline');
        await _uploading(tester, fixture, locale: locale);
        expect(
            find.descendant(
                of: find.byKey(_cancel), matching: find.text(cancel)),
            findsOneWidget);

        await _openCancelSheet(tester);
        await _confirmCancel(tester);
        fixture.uploadGate!.complete();
        await tester.pump(aiCaptionCancelQuotaRefreshDelay);
        await tester.pumpAndSettle();
        expect(find.text(charged ? free : neutral), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (locale, title, body, keep, confirm, busy, note) in [
    (
      const Locale('en'),
      'Cancelling now uses 1 credit',
      "The AI hasn't finished your caption. If you cancel, you won't get this caption and the credits are not returned.",
      'Keep waiting',
      'Cancel and use 1 credit',
      'Cancelling...',
      'Cancelled. Your text is unchanged. 1 credit used.'
    ),
    (
      const Locale('vi'),
      'Hủy bây giờ sẽ tốn 1 lượt AI',
      'AI chưa viết xong chú thích của bạn. Nếu hủy, bạn sẽ không nhận được chú thích này và lượt đã dùng không được trả lại.',
      'Tiếp tục chờ',
      'Hủy và dùng 1 lượt AI',
      'Đang hủy...',
      'Đã hủy. Chú thích cũ vẫn giữ nguyên. Đã dùng 1 lượt AI.'
    ),
    (
      const Locale('tl'),
      'Gagamit ng 1 credit kapag kinansela ngayon',
      'Hindi pa tapos ng AI ang caption mo. Kapag kinansela mo, hindi mo makukuha ang caption na ito at hindi ibabalik ang mga credit.',
      'Maghintay pa',
      'Kanselahin at gumamit ng 1 credit',
      'Kinakansela...',
      'Kinansela na. Hindi nagbago ang teksto mo. 1 credit ang nagamit.'
    ),
  ]) {
    testWidgets('${locale.languageCode} shows the warning and the credit note',
        (tester) async {
      final fixture = _Fixture();
      final held = Completer<CaptionGenerationCancelResult>();
      fixture.onCancel = (_) => held.future;
      await _writing(tester, fixture, locale: locale);

      await _openCancelSheet(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(_buttonText(tester, _keepWaiting), keep);
      expect(_buttonText(tester, _confirm), confirm);
      await _confirmCancel(tester);
      expect(_generateLabel(tester), busy);

      held.complete(const CaptionGenerationCancelResult(
          cancelled: true, chargedCredits: 1));
      await tester.pump();
      await tester.pump();
      expect(find.text(note), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
