import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Indexed by step identity: 0 clip, 1 caption, 2 channels, 3 review.
const _stepNames = ['เลือกคลิป', 'เขียนแคปชั่น', 'เลือกช่องทาง', 'ตรวจทาน'];
const _stepKeys = [
  'uploader-step-video',
  'uploader-step-caption',
  'uploader-step-platforms',
  'uploader-step-review',
];
// The seller walks channels, clip, caption, review.
const _order = [2, 0, 1, 3];
const _nextLabels = {
  2: 'ถัดไป: เลือกคลิป',
  0: 'ถัดไป: เขียนแคปชั่น',
  1: 'ถัดไป: ตรวจทาน',
};

String _stepLabel(int index) =>
    'ขั้นตอนที่ ${_order.indexOf(index) + 1} จาก 4 · ${_stepNames[index]}';

class _SubmissionCalls {
  var readiness = 0;
  var uploads = 0;
  var posts = 0;

  void expectNoSubmission() {
    expect(readiness, 0);
    expect(uploads, 0);
    expect(posts, 0);
  }
}

Future<_SubmissionCalls> _openWizard(
  WidgetTester tester, {
  bool hasAccountIdentity = true,
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  final directory = Directory.systemTemp.createTempSync('postdee-nav-cues-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final video = File('${directory.path}${Platform.pathSeparator}seller.mp4')
    ..writeAsBytesSync(List<int>.filled(64, 1));
  final calls = _SubmissionCalls();
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: UploaderScreen(
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          fullScreen: true,
          draftStore: TestPublishDraftStore(),
          loadSocialConnections: () async => [
            SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              externalAccountId: hasAccountIdentity ? 'seller-tiktok' : null,
            ),
          ],
          pickVideo: () async => PickedVideoFile(
            name: 'seller.mp4',
            path: video.path,
            sizeBytes: video.lengthSync(),
            width: 1080,
            height: 1920,
          ),
          checkPublishingReadiness: () async {
            calls.readiness += 1;
            throw StateError('navigation must not prepare publishing');
          },
          createUpload: (_) async {
            calls.uploads += 1;
            throw StateError('navigation must not upload');
          },
          createPost: (_) async {
            calls.posts += 1;
            throw StateError('navigation must not publish');
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

Future<void> _pickVideo(WidgetTester tester) async {
  final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
  if (picker.evaluate().isEmpty) {
    await tester.scrollUntilVisible(picker, 180,
        scrollable: uploaderMainScroll);
  }
  await tester.ensureVisible(picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
  await tester.pumpAndSettle();
}

Future<void> _selectTikTok(WidgetTester tester) async {
  final channel = find.byKey(const ValueKey('uploader-platform-TIKTOK'));
  await tester.scrollUntilVisible(
    channel,
    250,
    scrollable: uploaderMainScroll,
  );
  await tester.ensureVisible(channel);
  await tester.pumpAndSettle();
  await tester.tap(channel);
  await tester.pumpAndSettle();
}

Future<void> _prepareReview(WidgetTester tester) async {
  await goToUploaderStep(tester, 0);
  await _pickVideo(tester);
  await goToUploaderStep(tester, 1);
  final field = find.byKey(const ValueKey('uploader-caption-field'));
  if (field.evaluate().isEmpty) {
    await tester.scrollUntilVisible(field, 180, scrollable: uploaderMainScroll);
  }
  await tester.ensureVisible(field);
  await tester.enterText(field, 'แคปชั่นสำหรับตรวจทาน');
  await goToUploaderStep(tester, 2);
  await _selectTikTok(tester);
}

Future<void> _requestReview(WidgetTester tester) async {
  await tester.pump();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final progress = find.byKey(const ValueKey('uploader-progress-3'));
  await tester.ensureVisible(progress);
  await tester.pump();
  await tester.tap(progress);
  await tester.pumpAndSettle();
}

void _expectCompleted(Set<int> completed) {
  for (var index = 0; index < 4; index += 1) {
    final indicator = find.byKey(ValueKey('uploader-progress-complete-$index'));
    expect(
        indicator, completed.contains(index) ? findsOneWidget : findsNothing);
  }
}

Finder _connectorFill(int index) =>
    find.byKey(ValueKey('uploader-progress-connector-fill-$index'));

double _fillFactor(WidgetTester tester, int index) =>
    tester.widget<FractionallySizedBox>(_connectorFill(index)).widthFactor!;

/// A finished step's line is green from edge to edge; any other line is empty.
/// A line carries the identity of the step it leaves, so review has none.
void _expectConnectorFill(WidgetTester tester, Set<int> completed) {
  for (final index in _order.take(3)) {
    final line = tester
        .getRect(find.byKey(ValueKey('uploader-progress-connector-$index')));
    if (completed.contains(index)) {
      expect(_fillFactor(tester, index), 1);
      final fill = tester.getRect(_connectorFill(index));
      expect(fill.left, closeTo(line.left, 0.5));
      expect(fill.width, closeTo(line.width, 0.5));
      expect(fill.height, closeTo(line.height, 0.5));
    } else {
      expect(_fillFactor(tester, index), 0);
    }
    expect(
        find.ancestor(
            of: _connectorFill(index), matching: find.byType(IgnorePointer)),
        findsWidgets);
    expect(
        find.ancestor(
            of: _connectorFill(index),
            matching: find.byType(ExcludeSemantics)),
        findsWidgets);
  }
}

void _expectProgressSemantics(
  WidgetTester tester, {
  required int currentStep,
  required Set<int> completed,
}) {
  for (var index = 0; index < 4; index += 1) {
    final node = tester.getSemantics(
      find.byKey(ValueKey('uploader-progress-$index')),
    );
    expect(
      node.label,
      '${_stepLabel(index)}${completed.contains(index) ? ' เสร็จแล้ว' : ''}',
    );
    expect(
      node,
      isSemantics(
        isButton: true,
        hasTapAction: true,
        isSelected: index == currentStep,
      ),
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final configuration in [
    (width: 393.0, textScale: 1.0),
    (width: 320.0, textScale: 1.0),
    (width: 320.0, textScale: 2.0),
  ]) {
    testWidgets(
        'progress lines join circle edges at ${configuration.width}dp and ${configuration.textScale}x text',
        (tester) async {
      tester.view.physicalSize = Size(configuration.width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      try {
        final calls =
            await _openWizard(tester, textScale: configuration.textScale);
        for (final step in _order) {
          if (step == 3) await _prepareReview(tester);
          await goToUploaderStep(tester, step);
          final circles = [
            for (var index = 0; index < 4; index += 1)
              tester.getRect(
                  find.byKey(ValueKey('uploader-progress-circle-$index'))),
          ];
          for (var place = 0; place < 3; place += 1) {
            // The line leaving the step at [place] reaches the next one.
            final from = _order[place];
            final to = _order[place + 1];
            final connector =
                find.byKey(ValueKey('uploader-progress-connector-$from'));
            expect(connector, findsOneWidget);
            final line = tester.getRect(connector);
            expect(line.left, closeTo(circles[from].right, 0.5));
            expect(line.right, closeTo(circles[to].left, 0.5));
            expect(line.center.dy, closeTo(circles[from].center.dy, 0.5));
            expect(line.center.dy, closeTo(circles[to].center.dy, 0.5));
            expect(line.width, greaterThan(0));
            expect(line.height, inInclusiveRange(1, 2));
            expect(
                find.ancestor(
                    of: connector, matching: find.byType(IgnorePointer)),
                findsWidgets);
            expect(
                find.ancestor(
                    of: connector, matching: find.byType(ExcludeSemantics)),
                findsWidgets);
          }
          _expectProgressSemantics(tester,
              currentStep: step, completed: step == 3 ? {0, 1, 2} : {});
          // The lines land on a spring; let them come to rest first.
          await tester.pumpAndSettle();
          _expectConnectorFill(tester, step == 3 ? {0, 1, 2} : {});
          expect(tester.takeException(), isNull);
        }
        calls.expectNoSubmission();
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('progress lines spring toward the finished steps and checks pop',
      (tester) async {
    final calls = await _openWizard(tester);
    await _prepareReview(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    _expectConnectorFill(tester, {0, 1, 2});

    // Going back to the first step (channels) empties the lines on a
    // spring, not a cut.
    await tester.tap(find.byKey(const ValueKey('uploader-progress-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_fillFactor(tester, 2), allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    _expectConnectorFill(tester, {});
    _expectCompleted({});

    // Moving on fills the first line and pops the channels step's check in.
    await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(_fillFactor(tester, 2), allOf(greaterThan(0), lessThan(1)));
    final check = find.byKey(const ValueKey('uploader-progress-complete-2'));
    expect(check, findsOneWidget);
    final pop = find.ancestor(of: check, matching: find.byType(Transform));
    expect(tester.widget<Transform>(pop.first).transform.storage[0],
        lessThan(1));
    await tester.pumpAndSettle();
    expect(_fillFactor(tester, 2), 1);
    expect(tester.widget<Transform>(pop.first).transform.storage[0], 1);
    expect(tester.takeException(), isNull);
    calls.expectNoSubmission();
  });

  testWidgets('reduced motion shows the progress lines at rest at once',
      (tester) async {
    final calls = await _openWizard(tester, reducedMotion: true);
    await _prepareReview(tester);
    await goToUploaderStep(tester, 3);
    _expectConnectorFill(tester, {0, 1, 2});
    // Back to the first step (channels): every line empties at once.
    await tester.tap(find.byKey(const ValueKey('uploader-progress-2')));
    await tester.pump();
    expect(_fillFactor(tester, 2), 0);
    expect(_fillFactor(tester, 0), 0);
    expect(_fillFactor(tester, 1), 0);
    await tester.pumpAndSettle();
    _expectConnectorFill(tester, {});
    calls.expectNoSubmission();
  });

  testWidgets('names the current stage and the next destination in every stage',
      (tester) async {
    final calls = await _openWizard(tester);
    for (final index in _order) {
      if (index == 3) await _prepareReview(tester);
      await goToUploaderStep(tester, index);
      expect(
          find.descendant(
              of: find.byKey(ValueKey(_stepKeys[index])),
              matching: find.text(_stepNames[index])),
          findsOneWidget);
      if (index != 3) {
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('uploader-wizard-next')),
            matching: find.text(_nextLabels[index]!),
          ),
          findsOneWidget,
        );
        expect(
            find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
      } else {
        expect(
            find.byKey(const ValueKey('uploader-wizard-next')), findsNothing);
        expect(find.byKey(const ValueKey('publish-review-confirm')),
            findsOneWidget);
      }
    }
    calls.expectNoSubmission();
  });

  testWidgets(
      'skipping to review returns to the missing clip and keeps stages incomplete',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final calls = await _openWizard(tester);
      // Channels come first: with none chosen review stops there.
      await _requestReview(tester);
      expect(
          find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
      expect(find.text('เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน'), findsOneWidget);
      _expectCompleted({});
      _expectProgressSemantics(tester, currentStep: 2, completed: {});

      await _selectTikTok(tester);
      await _requestReview(tester);
      expect(find.byKey(const ValueKey('uploader-step-video')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
      expect(find.text('เลือกวิดีโอจากเครื่องก่อน'), findsOneWidget);
      // Only the channels before the clip are done.
      _expectCompleted({2});
      _expectProgressSemantics(tester, currentStep: 0, completed: {2});
      calls.expectNoSubmission();
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'completed checks follow valid work and back keeps the clip caption and channel',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final calls = await _openWizard(tester);
      await _selectTikTok(tester);
      await _next(tester);
      _expectCompleted({2});
      await _pickVideo(tester);
      await _next(tester);
      _expectCompleted({2, 0});
      await tester.enterText(
        find.byKey(const ValueKey('uploader-caption-field')),
        'แคปชั่นที่เก็บไว้',
      );
      await _next(tester);
      _expectCompleted({0, 1, 2});
      _expectProgressSemantics(tester, currentStep: 3, completed: {0, 1, 2});

      await tester.tap(find.byKey(const ValueKey('uploader-wizard-back')));
      await tester.pumpAndSettle();
      final caption = tester.widget<TextField>(
        find.byKey(const ValueKey('uploader-caption-field')),
      );
      expect(caption.controller!.text, 'แคปชั่นที่เก็บไว้');
      _expectCompleted({2, 0});
      await tester.tap(find.byKey(const ValueKey('uploader-wizard-back')));
      await tester.pumpAndSettle();
      expect(find.text('seller.mp4'), findsOneWidget);
      _expectCompleted({2});
      await tester.tap(find.byKey(const ValueKey('uploader-wizard-back')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('uploader-platform-settings-TIKTOK')),
        findsOneWidget,
      );
      _expectCompleted({});
      calls.expectNoSubmission();
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'clearing a previous caption removes its check without clearing other work',
      (tester) async {
    final calls = await _openWizard(tester);
    await goToUploaderStep(tester, 0);
    await _pickVideo(tester);
    await goToUploaderStep(tester, 1);
    await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')),
      'ข้อความเดิม',
    );
    await goToUploaderStep(tester, 2);
    await _selectTikTok(tester);
    await goToUploaderStep(tester, 3);
    _expectCompleted({0, 1, 2});
    await goToUploaderStep(tester, 1);
    await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')),
      '  \n  ',
    );
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-caption-field')))
            .controller!
            .text
            .trim(),
        isEmpty);
    await _requestReview(tester);
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-caption-field')))
            .focusNode!
            .hasFocus,
        isTrue);
    expect(find.byKey(const ValueKey('uploader-caption-required-notice')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    // The channels and the clip before the caption stay done.
    _expectCompleted({2, 0});
    await goToUploaderStep(tester, 2);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-platform-TIKTOK')),
            matching: find.byIcon(Icons.check_circle_rounded)),
        findsOneWidget);
    calls.expectNoSubmission();
  });

  testWidgets(
      'a selected destination without account identity stays incomplete',
      (tester) async {
    final calls = await _openWizard(tester, hasAccountIdentity: false);
    await goToUploaderStep(tester, 0);
    await _pickVideo(tester);
    await goToUploaderStep(tester, 1);
    await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')),
      'พร้อมเขียนแคปชั่น',
    );
    await goToUploaderStep(tester, 2);
    await _selectTikTok(tester);
    await _requestReview(tester);
    // Channels are first, so nothing before them can be done.
    _expectCompleted({});
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(find.textContaining('ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน'),
        findsOneWidget);
    // From the caption step the clip is done but the channels are not.
    await goToUploaderStep(tester, 1);
    _expectCompleted({0});
    calls.expectNoSubmission();
  });

  testWidgets(
      '320dp at 200 percent text keeps all new headers and action labels usable',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = await _openWizard(tester, textScale: 2);
    for (final index in _order) {
      if (index == 3) await _prepareReview(tester);
      await goToUploaderStep(tester, index);
      expect(tester.takeException(), isNull);
      final header = find.byKey(ValueKey(_stepKeys[index]));
      expect(
          find.descendant(
              of: find.byKey(ValueKey(_stepKeys[index])),
              matching: find.text(_stepNames[index])),
          findsOneWidget);
      final headerRect = tester.getRect(header);
      expect(headerRect.left, greaterThanOrEqualTo(0));
      expect(headerRect.right, lessThanOrEqualTo(320));
      final action = find.byKey(ValueKey(
        index != 3 ? 'uploader-wizard-next' : 'publish-review-confirm',
      ));
      final actionRect = tester.getRect(action);
      expect(actionRect.left, greaterThanOrEqualTo(0));
      expect(actionRect.right, lessThanOrEqualTo(320));
      expect(actionRect.bottom, lessThanOrEqualTo(900));
      if (index != 3) {
        expect(
          find.descendant(of: action, matching: find.text(_nextLabels[index]!)),
          findsOneWidget,
        );
      }
    }
    calls.expectNoSubmission();
  });
}
