import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_set_result.dart';

import 'support/haptic_recorder.dart';
import 'support/line_break_expectations.dart';
import 'support/sound_recorder.dart';

void _resumeMotionTest(WidgetTester tester) {
  final binding = tester.binding;
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

final _successMark = find.byKey(const ValueKey('publish-flow-success-mark'));

/// The horizontal scale; the depth axis of a 2D scale always stays 1.
double _scaleX(WidgetTester tester, Finder transform) =>
    tester.widget<Transform>(transform).transform.storage[0];

double _successScale(WidgetTester tester) => _scaleX(tester,
    find.descendant(of: _successMark, matching: find.byType(Transform)).first);

double _checkDrawn(WidgetTester tester) => tester
    .widget<Align>(find.byKey(const ValueKey('publish-flow-success-check')))
    .widthFactor!;

void main() {
  for (final mode in ['reduced', 'ticker', 'background']) {
    for (final outcome in ['done', 'error']) {
      testWidgets('motion audit $mode settles $outcome and retains its action',
          (tester) async {
        addTearDown(() => _resumeMotionTest(tester));
        _resumeMotionTest(tester);
        final operation = Completer<QueuedPostResult?>();
        final actions = <PublishFlowAction?>[];
        var attempts = 0;
        const post = QueuedPostResult(
          id: 'motion-result',
          videoS3Key: 'uploads/motion.mp4',
          platforms: ['TIKTOK'],
          status: 'QUEUED',
        );
        final screen = PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) {
            attempts++;
            return attempts == 1 ? operation.future : Future.value(post);
          },
        );
        Widget host({bool blocked = false}) => MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: mode == 'reduced' && blocked),
                child: TickerMode(
                    enabled: mode != 'ticker' || !blocked, child: child!),
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: FilledButton(
                    onPressed: () => Navigator.of(context)
                        .push<PublishFlowAction>(
                            MaterialPageRoute(builder: (_) => screen))
                        .then(actions.add),
                    child: const Text('เปิดการส่งทดสอบ'),
                  ),
                ),
              ),
            );
        await tester.pumpWidget(host());
        await tester.tap(find.text('เปิดการส่งทดสอบ'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(attempts, 1);
        if (outcome == 'done') {
          operation.complete(post);
        } else {
          operation.completeError(const ApiException('เครือข่ายทดสอบไม่พร้อม'));
        }
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        final result = find.byKey(ValueKey('publish-flow-$outcome'));
        double opacity() => tester
            .widget<FadeTransition>(find
                .ancestor(of: result, matching: find.byType(FadeTransition))
                .first)
            .opacity
            .value;
        expect(opacity(), allOf(greaterThan(0), lessThan(1)));
        final button = find.byKey(ValueKey(
            outcome == 'done' ? 'publish-flow-finish' : 'publish-flow-retry'));
        final resultElement = tester.element(result);
        final buttonState = tester.state(button);
        final bounds = tester.getRect(button);
        if (mode == 'background') {
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.paused);
          await tester.pump();
        } else {
          await tester.pumpWidget(host(blocked: true));
        }
        expect(opacity(), 1,
            reason:
                'The current result must become fully visible immediately.');
        expect(tester.element(result), same(resultElement));
        expect(tester.state(button), same(buttonState));
        expect(tester.getRect(button), bounds);
        expect(
            find.byKey(const ValueKey('publish-flow-posting')), findsNothing);
        expect(attempts, 1);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        if (mode == 'background') {
          _resumeMotionTest(tester);
          await tester.pump();
        } else {
          await tester.pumpWidget(host());
        }
        expect(opacity(), 1);
        await tester.pump(const Duration(milliseconds: 40));
        expect(opacity(), 1);
        if (outcome == 'error') {
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(attempts, 2);
          expect(
              find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
        }
        await tester.tap(find.byKey(const ValueKey('publish-flow-finish')));
        await tester.pumpAndSettle();
        expect(actions, [PublishFlowAction.finish]);
        expect(attempts, outcome == 'error' ? 2 : 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'decorative motion does not advance progress or repeat publishing',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
          ],
          isScheduled: false,
          publish: (reportProgress) {
            attempts++;
            reportProgress(const PublishFlowProgress(
              stage: PublishFlowStage.uploadingVideo,
              fraction: 0.55,
            ));
            return operation.future;
          },
        ),
      ),
    );
    await tester.pump();
    final orbit = find.byKey(const ValueKey('publish-flow-orbit'));
    expect(orbit, findsOneWidget);
    expect(find.byKey(const ValueKey('publish-flow-sheen')), findsOneWidget);
    final firstTurn = tester.widget<RotationTransition>(orbit).turns.value;
    await tester.pump(const Duration(milliseconds: 230));
    expect(
        tester.widget<RotationTransition>(orbit).turns.value, isNot(firstTurn));
    await tester.pump(const Duration(seconds: 12));
    expect(attempts, 1);
    expect(find.text('55%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('publish-flow-progress')))
          .value,
      0.55,
    );
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('YouTube Shorts'), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-flow-done')), findsNothing);
    expect(tester.takeException(), isNull);
    operation.complete(const QueuedPostResult(
      id: 'real-progress-only',
      videoS3Key: 'uploads/motion.mp4',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      status: 'QUEUED',
    ));
    await tester.pumpAndSettle();
  });

  for (final mode in ['reduced', 'ticker', 'background']) {
    testWidgets('pending motion stops for $mode and resumes without a new post',
        (tester) async {
      addTearDown(() => _resumeMotionTest(tester));
      _resumeMotionTest(tester);
      final operation = Completer<QueuedPostResult?>();
      var attempts = 0;
      final screen = PublishFlowScreen(
        platforms: const [SocialPlatform.youtubeShorts],
        isScheduled: false,
        publish: (_) {
          attempts++;
          return operation.future;
        },
      );
      Widget host({bool blocked = false}) => MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: mode == 'reduced' && blocked),
              child: TickerMode(
                  enabled: mode != 'ticker' || !blocked, child: child!),
            ),
            home: screen,
          );
      await tester.pumpWidget(host());
      await tester.pump();
      final orbit = find.byKey(const ValueKey('publish-flow-orbit'));
      expect(orbit, findsOneWidget);
      final firstTurn = tester.widget<RotationTransition>(orbit).turns.value;
      await tester.pump(const Duration(milliseconds: 230));
      expect(tester.widget<RotationTransition>(orbit).turns.value,
          isNot(firstTurn));
      if (mode == 'background') {
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
      } else {
        await tester.pumpWidget(host(blocked: true));
      }
      expect(find.byKey(const ValueKey('publish-flow-sheen')), findsNothing);
      final stoppedTurn = tester.widget<RotationTransition>(orbit).turns.value;
      await tester.pump(const Duration(seconds: 3));
      expect(tester.widget<RotationTransition>(orbit).turns.value, stoppedTurn);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(attempts, 1);
      expect(find.text('5%'), findsOneWidget);
      if (mode == 'background') {
        _resumeMotionTest(tester);
        await tester.pump();
      } else {
        await tester.pumpWidget(host());
      }
      expect(find.byKey(const ValueKey('publish-flow-sheen')), findsOneWidget);
      final resumedTurn = tester.widget<RotationTransition>(orbit).turns.value;
      await tester.pump(const Duration(milliseconds: 230));
      expect(tester.widget<RotationTransition>(orbit).turns.value,
          isNot(resumedTurn));
      expect(attempts, 1);
      operation.complete(const QueuedPostResult(
        id: 'resumed-publish',
        videoS3Key: 'uploads/motion.mp4',
        platforms: ['YOUTUBE_SHORTS'],
        status: 'QUEUED',
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the three steps follow reported stages rather than elapsed time',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    late PublishProgressReporter reportProgress;
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.youtubeShorts],
          isScheduled: true,
          publish: (reporter) {
            reportProgress = reporter;
            return operation.future;
          },
        ),
      ),
    );
    await tester.pump();
    const stepKeys = ['prepare', 'upload', 'queue'];
    const stages = [
      (PublishFlowStage.preparing, 0),
      (PublishFlowStage.checkingAvailability, 0),
      (PublishFlowStage.checkingPlan, 0),
      (PublishFlowStage.uploadingVideo, 1),
      (PublishFlowStage.retryingUpload, 1),
      (PublishFlowStage.uploadingCover, 1),
      (PublishFlowStage.creatingPost, 2),
      (PublishFlowStage.finalizing, 2),
    ];
    for (final (stage, activeStep) in stages) {
      reportProgress(PublishFlowProgress(stage: stage, fraction: 0.55));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      for (var step = 0; step < stepKeys.length; step++) {
        final semantics = tester.widget<Semantics>(find.byKey(
          ValueKey('publish-flow-step-${stepKeys[step]}'),
        ));
        expect(
          semantics.properties.value,
          step < activeStep
              ? 'เสร็จแล้ว'
              : step == activeStep
                  ? 'กำลังทำ'
                  : 'รอขั้นตอน',
          reason: '$stage must report the actual state of ${stepKeys[step]}.',
        );
      }
      expect(find.text('55%'), findsOneWidget);
    }
    operation.complete(const QueuedPostResult(
      id: 'scheduled-stages',
      videoS3Key: 'uploads/motion.mp4',
      platforms: ['YOUTUBE_SHORTS'],
      status: 'SCHEDULED',
    ));
    await tester.pumpAndSettle();
    expect(find.text('ตั้งเวลาโพสต์แล้ว'), findsOneWidget);
  });

  for (final outcome in ['done', 'error']) {
    testWidgets('pending loops are disposed when publishing ends with $outcome',
        (tester) async {
      final operation = Completer<QueuedPostResult?>();
      var attempts = 0;
      await tester.pumpWidget(MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) {
            attempts++;
            return operation.future;
          },
        ),
      ));
      await tester.pump();
      expect(find.byKey(const ValueKey('publish-flow-orbit')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 230));
      if (outcome == 'done') {
        operation.complete(const QueuedPostResult(
          id: 'ended-motion',
          videoS3Key: 'uploads/motion.mp4',
          platforms: ['TIKTOK'],
          status: 'QUEUED',
        ));
      } else {
        operation.completeError(const ApiException('ทดสอบเครือข่ายขัดข้อง'));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('publish-flow-$outcome')), findsOneWidget);
      expect(find.byKey(const ValueKey('publish-flow-orbit')), findsNothing);
      expect(find.byKey(const ValueKey('publish-flow-sheen')), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(seconds: 5));
      expect(attempts, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'motion, all destinations and steps fit 320dp at 200 percent text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: PublishFlowScreen(
        platforms: const [
          SocialPlatform.tiktok,
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
          SocialPlatform.facebookReels,
        ],
        isScheduled: false,
        publish: (reporter) {
          reporter(const PublishFlowProgress(
              stage: PublishFlowStage.creatingPost, fraction: 0.9));
          return operation.future;
        },
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 230));
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('YouTube Shorts'), findsOneWidget);
    expect(find.text('Instagram Reels'), findsOneWidget);
    expect(find.text('Facebook Reels'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('publish-flow-step-queue')), findsOneWidget);
    operation.complete(const QueuedPostResult(
      id: 'narrow-motion',
      videoS3Key: 'uploads/motion.mp4',
      platforms: [
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'INSTAGRAM_REELS',
        'FACEBOOK_REELS'
      ],
      status: 'QUEUED',
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final status in ['QUEUED', 'PUBLISHING', 'PUBLISHED']) {
    testWidgets('an accepted $status post gives one success touch and sound',
        (tester) async {
      final haptics = recordHaptics(tester);
      final sounds = recordSounds(tester);
      final operation = Completer<QueuedPostResult?>();
      await tester.pumpWidget(MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) => operation.future,
        ),
      ));
      await tester.pump();
      expect(haptics, isEmpty);
      expect(sounds, isEmpty);

      operation.complete(QueuedPostResult(
        id: 'post-haptic',
        videoS3Key: 'uploads/video.mp4',
        platforms: const ['TIKTOK'],
        status: status,
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
      expect(sounds, ['success']);
    });
  }

  for (final status in ['PARTIAL_PUBLISHED', 'FAILED']) {
    testWidgets('a $status post gives one needs-attention touch and sound',
        (tester) async {
      final haptics = recordHaptics(tester);
      final sounds = recordSounds(tester);
      await tester.pumpWidget(MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) async => QueuedPostResult(
            id: 'post-$status',
            videoS3Key: 'uploads/video.mp4',
            platforms: const ['TIKTOK'],
            status: status,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      // HapticFeedback.vibrate() reaches the platform without an argument.
      expect(haptics, [null]);
      expect(sounds, ['failure']);
    });
  }

  testWidgets('an UNKNOWN_REMOTE_STATE post gives no touch or sound',
      (tester) async {
    final haptics = recordHaptics(tester);
    final sounds = recordSounds(tester);
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) async => const QueuedPostResult(
          id: 'post-unknown',
          videoS3Key: 'uploads/video.mp4',
          platforms: ['TIKTOK'],
          status: 'UNKNOWN_REMOTE_STATE',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    expect(haptics, isEmpty);
    expect(sounds, isEmpty);
  });

  testWidgets('a post that could not be sent gives one needs-attention touch '
      'and sound', (tester) async {
    final haptics = recordHaptics(tester);
    final sounds = recordSounds(tester);
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) async => throw const ApiException('network down'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    expect(haptics, [null]);
    expect(sounds, ['failure']);
  });

  testWidgets('Try again that fails again sounds again after the 1500 ms wait',
      (tester) async {
    final haptics = recordHaptics(tester);
    final sounds = recordSounds(tester);
    var attempts = 0;
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) async {
          attempts++;
          throw const ApiException('network down');
        },
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    expect(sounds, ['failure']);

    // A quick second failure still gives touch feedback but no second sound.
    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(attempts, 2);
    expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    expect(haptics, [null, null]);
    expect(sounds, ['failure']);

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(attempts, 3);
    expect(haptics, [null, null, null]);
    expect(sounds, ['failure', 'failure']);
    await tester.pumpAndSettle();
  });

  testWidgets('a cancelled post gives no touch or sound', (tester) async {
    final haptics = recordHaptics(tester);
    final sounds = recordSounds(tester);
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) async => null,
      ),
    ));
    await tester.pumpAndSettle();
    expect(haptics, isEmpty);
    expect(sounds, isEmpty);
    expect(find.byKey(const ValueKey('publish-flow-done')), findsNothing);
  });

  testWidgets('shows posting progress and an honest queued screen',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();

    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
          ],
          isScheduled: false,
          publish: (reportProgress) {
            reportProgress(
              const PublishFlowProgress(
                stage: PublishFlowStage.uploadingVideo,
                fraction: 0.55,
              ),
            );
            return operation.future;
          },
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('publish-flow-posting')),
      findsOneWidget,
    );
    expect(find.text('กำลังอัปโหลดวิดีโอ'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);
    expect(find.text('กำลังดำเนินการสำหรับ 2 ช่องทาง'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byKey(const ValueKey('publish-flow-progress')),
          )
          .value,
      0.55,
    );

    operation.complete(
      const QueuedPostResult(
        id: 'post-1',
        videoS3Key: 'uploads/video.mp4',
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        status: 'QUEUED',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    expect(find.text('PostDee รับโพสต์แล้ว'), findsOneWidget);
    expect(
      find.text('PostDee รับโพสต์สำหรับ 2 ช่องทางแล้ว กำลังส่ง'),
      findsOneWidget,
    );
    expect(find.text('โพสต์สำเร็จ!'), findsNothing);
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('YouTube Shorts'), findsOneWidget);
    expect(find.text('เสร็จสิ้น'), findsOneWidget);
    expect(find.text('ดูสถิติโพสต์'), findsNothing);
    expect(find.byKey(const ValueKey('publish-flow-analytics')), findsNothing);
  });

  testWidgets('pending progress explains foreground use before Back is pressed',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(MaterialApp(home: PublishFlowScreen(
      platforms: const [SocialPlatform.youtubeShorts], isScheduled: false,
      publish: (_) => operation.future,
    )));
    await tester.pump();
    expect(find.byKey(const ValueKey('publish-flow-foreground-notice')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    operation.complete(null);
    await tester.pump();
  });

  for (final status in ['QUEUED', 'FAILED', 'PARTIAL_PUBLISHED']) {
    testWidgets('done $status opens its original post without publishing again',
        (tester) async {
      var publishes = 0;
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(home: PublishFlowScreen(
        platforms: const [SocialPlatform.youtubeShorts], isScheduled: false,
        onViewPost: opened.add,
        publish: (_) async {
          publishes++;
          return QueuedPostResult(id: 'original-$status',
              videoS3Key: 'uploads/original.mp4',
              platforms: const ['YOUTUBE_SHORTS'], status: status,
              idempotentReplay: true);
        },
      )));
      await tester.pumpAndSettle();
      if (status == 'FAILED') {
        expect(find.text('ส่งไม่สำเร็จ'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        expect(find.text('PostDee รับโพสต์แล้ว'), findsNothing);
      }
      final detail = find.byKey(const ValueKey('publish-flow-view-post'));
      await tester.ensureVisible(detail);
      await tester.tap(detail);
      await tester.pumpAndSettle();
      expect(opened, ['original-$status']);
      expect(publishes, 1);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    });
  }

  testWidgets('a completed result cannot open after the sign-in session changes',
      (tester) async {
    final previous = PostDeeAuthSessionStore.instance.session;
    addTearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'original-owner'));
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(home: PublishFlowScreen(
      platforms: const [SocialPlatform.youtubeShorts], isScheduled: false,
      onViewPost: opened.add,
      publish: (_) async => const QueuedPostResult(
          id: 'original-owner-post', videoS3Key: 'uploads/original.mp4',
          platforms: ['YOUTUBE_SHORTS'], status: 'QUEUED'),
    )));
    await tester.pumpAndSettle();
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'replacement-owner'));
    final detail = find.byKey(const ValueKey('publish-flow-view-post'));
    await tester.ensureVisible(detail);
    await tester.tap(detail);
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.textContaining('บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว'), findsOneWidget);
  });

  for (final testCase in const [
    (
      status: 'PUBLISHING',
      title: 'กำลังส่ง',
      body: 'ระบบกำลังส่ง 1 ช่องทาง กรุณาตรวจผลอีกครั้งในหน้ารายการโพสต์',
    ),
    (
      status: 'PUBLISHED',
      title: 'ส่งสำเร็จ',
      body: 'ส่งครบ 1 ช่องทาง',
    ),
    (
      status: 'PARTIAL_PUBLISHED',
      title: 'ส่งสำเร็จบางช่องทาง',
      body:
          'ส่งสำเร็จบางช่องทาง เปิดรายละเอียดเพื่อดูว่าช่องทางไหนไม่สำเร็จ',
    ),
  ]) {
    testWidgets('shows truthful ${testCase.status} replay outcome',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PublishFlowScreen(
            platforms: const [SocialPlatform.youtubeShorts],
            isScheduled: false,
            publish: (_) async => QueuedPostResult(
              id: 'post-replay',
              videoS3Key: 'uploads/video.mp4',
              platforms: const ['YOUTUBE_SHORTS'],
              status: testCase.status,
              idempotentReplay: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text(testCase.title), findsOneWidget);
      expect(find.text('โพสต์นี้ส่งไปก่อนแล้ว ${testCase.body}'), findsOneWidget);
      expect(find.text('ส่งเข้าคิวแล้ว'), findsNothing);
    });
  }

  testWidgets('uses provider delivery outcomes on the done screen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) async => const QueuedPostResult(
            id: 'post-draft',
            videoS3Key: 'uploads/video.mp4',
            platforms: ['TIKTOK'],
            status: 'PUBLISHED',
            platformResults: [
              PostPlatformResult(
                postId: 'post-draft',
                platform: 'TIKTOK',
                status: 'PUBLISHED',
                deliveryOutcome: 'DRAFT',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('ส่งเป็นร่าง'), findsWidgets);
    expect(find.textContaining('ใช้เครดิตโพสต์แล้ว'), findsOneWidget);
    expect(find.byKey(const ValueKey('tiktok-draft-next-step')), findsOneWidget);
    expect(find.text('เผยแพร่ต่อใน TikTok'), findsOneWidget);
    expect(find.textContaining('Inbox'), findsOneWidget);
    expect(find.text('เผยแพร่สำเร็จ'), findsNothing);
  });

  testWidgets('reports mixed provider success and failure as partial',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
          ],
          isScheduled: false,
          publish: (_) async => const QueuedPostResult(
            id: 'post-partial',
            videoS3Key: 'uploads/video.mp4',
            platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
            status: 'PUBLISHED',
            platformResults: [
              PostPlatformResult(
                postId: 'post-partial',
                platform: 'TIKTOK',
                status: 'PUBLISHED',
                deliveryOutcome: 'DRAFT',
              ),
              PostPlatformResult(
                postId: 'post-partial',
                platform: 'YOUTUBE_SHORTS',
                status: 'FAILED',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('ส่งสำเร็จบางช่องทาง'), findsOneWidget);
    expect(find.textContaining('ช่องทางไหนไม่สำเร็จ'), findsOneWidget);
    expect(find.textContaining('TikTok · ส่งเป็นร่าง'), findsOneWidget);
    expect(find.byKey(const ValueKey('tiktok-draft-next-step')), findsOneWidget);
  });

  testWidgets('does not call an unknown provider outcome successful',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) async => const QueuedPostResult(
            id: 'post-unknown',
            videoS3Key: 'uploads/video.mp4',
            platforms: ['TIKTOK'],
            status: 'PUBLISHED',
            platformResults: [
              PostPlatformResult(
                postId: 'post-unknown',
                platform: 'TIKTOK',
                status: 'PUBLISHED',
                deliveryOutcome: 'FUTURE_OUTCOME',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('ไม่ทราบผล'), findsOneWidget);
    expect(find.textContaining('ยังบอกไม่ได้ว่าโพสต์ขึ้นแบบไหน'), findsOneWidget);
    expect(find.text('ส่งสำเร็จ'), findsNothing);
    expect(_successMark, findsNothing,
        reason: 'An unconfirmed result must not land like a success.');
  });

  testWidgets('a partial result shows the warning mark, not the success check',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
          ],
          isScheduled: false,
          publish: (_) async => const QueuedPostResult(
            id: 'post-partial-mark',
            videoS3Key: 'uploads/video.mp4',
            platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
            status: 'PARTIAL_PUBLISHED',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('ส่งสำเร็จบางช่องทาง'), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-flow-partial-mark')),
        findsOneWidget);
    expect(_successMark, findsNothing,
        reason: 'Some channels were not sent, so it must not look done.');
  });

  testWidgets('a scheduled post shows when it will go out in local time',
      (tester) async {
    final at = DateTime.utc(2026, 11, 12, 10, 44);
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: true,
          scheduledAt: at,
          publish: (_) async => const QueuedPostResult(
            id: 'post-scheduled-at',
            videoS3Key: 'uploads/video.mp4',
            platforms: ['TIKTOK'],
            status: 'SCHEDULED',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('ตั้งเวลาโพสต์แล้ว'), findsOneWidget);
    final when = postDeeDateTime(at.toLocal(), languageCode: 'th');
    final line = find.byKey(const ValueKey('publish-flow-scheduled-at'));
    expect(line, findsOneWidget);
    expect(tester.widget<Text>(line).data, 'จะโพสต์ $when');
    expect(find.byKey(const ValueKey('publish-flow-partial-mark')),
        findsNothing);
  });

  testWidgets('a scheduled post without a known time shows no time line',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: true,
          publish: (_) async => const QueuedPostResult(
            id: 'post-scheduled-no-time',
            videoS3Key: 'uploads/video.mp4',
            platforms: ['TIKTOK'],
            status: 'SCHEDULED',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('ตั้งเวลาโพสต์แล้ว'), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-flow-scheduled-at')),
        findsNothing);
  });

  testWidgets('an accepted post lands its check instead of snapping in',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) => operation.future,
      ),
    ));
    await tester.pump();
    operation.complete(const QueuedPostResult(
      id: 'post-landing',
      videoS3Key: 'uploads/video.mp4',
      platforms: ['TIKTOK'],
      status: 'QUEUED',
    ));
    await tester.pump();
    await tester.pump();
    expect(_successMark, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 40));
    expect(_successScale(tester), lessThan(1));
    expect(_checkDrawn(tester), lessThan(1));
    final doneButton = find.byKey(const ValueKey('publish-flow-finish'));
    final buttonBounds = tester.getRect(doneButton);

    await tester.pumpAndSettle();
    expect(_successScale(tester), 1);
    expect(_checkDrawn(tester), 1);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(tester.getRect(doneButton), buttonBounds,
        reason: 'The landing is paint-only; the layout never moves.');
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion shows the finished check at once',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) async => const QueuedPostResult(
          id: 'post-reduced',
          videoS3Key: 'uploads/video.mp4',
          platforms: ['TIKTOK'],
          status: 'QUEUED',
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(_successMark, findsOneWidget);
    expect(_successScale(tester), 1);
    expect(_checkDrawn(tester), 1);
  });

  testWidgets('a failed result shows its icon without the success landing',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (_) async => const QueuedPostResult(
          id: 'post-failed-mark',
          videoS3Key: 'uploads/video.mp4',
          platforms: ['TIKTOK'],
          status: 'FAILED',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    expect(_successMark, findsNothing);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  });

  testWidgets('a finished publishing step pops its check in', (tester) async {
    final operation = Completer<QueuedPostResult?>();
    late PublishProgressReporter reportProgress;
    await tester.pumpWidget(MaterialApp(
      home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok],
        isScheduled: false,
        publish: (reporter) {
          reportProgress = reporter;
          return operation.future;
        },
      ),
    ));
    await tester.pump();
    final prepare = find.byKey(const ValueKey('publish-flow-step-prepare'));
    Finder popIn() =>
        find.descendant(of: prepare, matching: find.byType(Transform));
    expect(popIn(), findsNothing);

    reportProgress(const PublishFlowProgress(
        stage: PublishFlowStage.uploadingVideo, fraction: 0.4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_scaleX(tester, popIn().first), lessThan(1));
    await tester.pump(const Duration(seconds: 2));
    expect(_scaleX(tester, popIn().first), 1);
    operation.complete(null);
    await tester.pumpAndSettle();
  });

  testWidgets('renders reported stage progress without inventing byte progress',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();
    late PublishProgressReporter reportProgress;

    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (reporter) {
            reportProgress = reporter;
            return operation.future;
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('กำลังเตรียมข้อมูล'), findsOneWidget);
    expect(find.text('5%'), findsOneWidget);

    reportProgress(
      const PublishFlowProgress(
        stage: PublishFlowStage.checkingPlan,
        fraction: 0.28,
      ),
    );
    await tester.pump();
    expect(find.text('กำลังตรวจสอบแพ็กเกจ'), findsOneWidget);
    expect(find.text('28%'), findsOneWidget);

    reportProgress(
      const PublishFlowProgress(
        stage: PublishFlowStage.creatingPost,
        fraction: 0.9,
      ),
    );
    await tester.pump();
    expect(find.text('กำลังสร้างโพสต์'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);

    operation.complete(
      const QueuedPostResult(
        id: 'post-progress',
        videoS3Key: 'uploads/video.mp4',
        platforms: ['TIKTOK'],
        status: 'QUEUED',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
  });

  testWidgets('shows a retryable error when the publish operation throws',
      (tester) async {
    var attempts = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (reportProgress) async {
            attempts += 1;
            if (attempts == 1) {
              throw const ApiException('เครือข่ายไม่พร้อม');
            }
            reportProgress(
              const PublishFlowProgress(
                stage: PublishFlowStage.creatingPost,
                fraction: 0.9,
              ),
            );
            return const QueuedPostResult(
              id: 'post-retry',
              videoS3Key: 'uploads/video.mp4',
              platforms: ['TIKTOK'],
              status: 'QUEUED',
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    expect(find.text('ส่งโพสต์ไม่สำเร็จ'), findsOneWidget);
    expect(find.text('เครือข่ายไม่พร้อม'), findsOneWidget);
    expect(find.text('ลองใหม่'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
  });

  testWidgets('blocks back while publishing and explains cancellation limits',
      (tester) async {
    final operation = Completer<QueuedPostResult?>();

    await tester.pumpWidget(
      MaterialApp(
        home: PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          publish: (_) => operation.future,
        ),
      ),
    );
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byKey(const ValueKey('publish-flow-posting')), findsOneWidget);
    expect(
      find.text('ยังยกเลิกไม่ได้ระหว่างส่งข้อมูล กรุณารอจนจบขั้นตอน'),
      findsOneWidget,
    );

    operation.complete(
      const QueuedPostResult(
        id: 'post-after-back',
        videoS3Key: 'uploads/video.mp4',
        platforms: ['TIKTOK'],
        status: 'QUEUED',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
  });

  testWidgets('progress remains usable at 393dp with 200 percent text',
      (tester) async {
    tester.view.physicalSize = const Size(393, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final operation = Completer<QueuedPostResult?>();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
            ),
            child: PublishFlowScreen(
              platforms: const [
                SocialPlatform.tiktok,
                SocialPlatform.youtubeShorts,
              ],
              isScheduled: false,
              publish: (_) => operation.future,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('5%'), findsOneWidget);

    operation.complete(
      const QueuedPostResult(
        id: 'post-large-text',
        videoS3Key: 'uploads/video.mp4',
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        status: 'QUEUED',
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('separate per-channel posts', () {
    final youtubeAt = DateTime(2026, 11, 15, 18, 30).toUtc();
    final facebookAt = DateTime(2026, 11, 16, 9, 0).toUtc();
    const tiktokPost = QueuedPostResult(
      id: 'post-tiktok',
      videoS3Key: 'uploads/shared.mp4',
      platforms: ['TIKTOK'],
      status: 'PUBLISHED',
      platformResults: [
        PostPlatformResult(
          postId: 'post-tiktok',
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'DRAFT',
        ),
      ],
    );
    const youtubePost = QueuedPostResult(
      id: 'post-youtube',
      videoS3Key: 'uploads/shared.mp4',
      platforms: ['YOUTUBE_SHORTS'],
      status: 'QUEUED',
    );
    const facebookPost = QueuedPostResult(
      id: 'post-facebook',
      videoS3Key: 'uploads/shared.mp4',
      platforms: ['FACEBOOK_REELS'],
      status: 'QUEUED',
    );

    String timeOf(WidgetTester tester, SocialPlatform platform) => tester
        .widget<Text>(find.byKey(
            ValueKey('publish-flow-separate-row-${platform.apiValue}-time')))
        .data!;

    testWidgets('the done view lists each channel with its own time',
        (tester) async {
      final opened = <String>[];
      var publishes = 0;
      await tester.pumpWidget(MaterialApp(
          home: PublishFlowScreen(
        platforms: const [
          SocialPlatform.tiktok,
          SocialPlatform.youtubeShorts,
          SocialPlatform.facebookReels,
        ],
        isScheduled: true,
        onViewPost: opened.add,
        separateSchedule: {
          SocialPlatform.tiktok: null,
          SocialPlatform.youtubeShorts: youtubeAt,
          SocialPlatform.facebookReels: facebookAt,
        },
        readSeparatePosts: () => const [tiktokPost, youtubePost, facebookPost],
        publish: (_) async {
          publishes++;
          return facebookPost;
        },
      )));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
          findsOneWidget);
      expect(timeOf(tester, SocialPlatform.tiktok), 'โพสต์เลย · ส่งเป็นร่าง');
      expect(timeOf(tester, SocialPlatform.youtubeShorts),
          postDeeDateTime(youtubeAt, languageCode: 'th'));
      expect(timeOf(tester, SocialPlatform.facebookReels),
          postDeeDateTime(facebookAt, languageCode: 'th'));
      expect(find.byKey(const ValueKey('publish-flow-view-post')), findsNothing);
      expect(find.byKey(const ValueKey('publish-flow-finish')), findsOneWidget);
      // The TikTok post is not the last one, yet its draft still gets the
      // next-step card.
      expect(find.byKey(const ValueKey('tiktok-draft-next-step')),
          findsOneWidget);

      for (final platform in [
        SocialPlatform.youtubeShorts,
        SocialPlatform.tiktok,
        SocialPlatform.facebookReels,
      ]) {
        final row =
            find.byKey(ValueKey('publish-flow-separate-row-${platform.apiValue}'));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
      }
      expect(opened, ['post-youtube', 'post-tiktok', 'post-facebook']);
      expect(publishes, 1);
    });

    testWidgets('a channel without an accepted post is not tappable',
        (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(MaterialApp(
          home: PublishFlowScreen(
        platforms: const [SocialPlatform.youtubeShorts, SocialPlatform.tiktok],
        isScheduled: true,
        onViewPost: opened.add,
        separateSchedule: {
          SocialPlatform.youtubeShorts: youtubeAt,
          SocialPlatform.tiktok: null,
        },
        readSeparatePosts: () => const [youtubePost],
        publish: (_) async => youtubePost,
      )));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('publish-flow-separate-row-TIKTOK'));
      await tester.ensureVisible(row);
      await tester.tap(row, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(
          find.descendant(of: row, matching: find.byIcon(Icons.chevron_right)),
          findsNothing);
    });

    testWidgets('without a separate schedule the done view is unchanged',
        (tester) async {
      var reads = 0;
      await tester.pumpWidget(MaterialApp(
          home: PublishFlowScreen(
        platforms: const [SocialPlatform.youtubeShorts],
        isScheduled: false,
        readSeparatePosts: () {
          reads++;
          return const [];
        },
        publish: (_) async => youtubePost,
      )));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-separate-rows')),
          findsNothing);
      expect(find.byKey(const ValueKey('publish-flow-view-post')),
          findsOneWidget);
      expect(find.text('YouTube Shorts'), findsOneWidget);
      expect(reads, 0);
    });
  });

  group('error note', () {
    const note =
        'PostDee รับแล้ว 1 จาก 3 ช่องทาง ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ';
    const noteKey = ValueKey('publish-flow-error-note');

    Future<void> pumpFailure(WidgetTester tester,
        {String? Function()? readErrorNote}) async {
      await tester.pumpWidget(MaterialApp(
          home: PublishFlowScreen(
        platforms: const [SocialPlatform.tiktok, SocialPlatform.youtubeShorts],
        isScheduled: false,
        readErrorNote: readErrorNote,
        publish: (_) async => throw const ApiException('เครือข่ายไม่พร้อม'),
      )));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);
    }

    testWidgets('a supplied note sits above the cause', (tester) async {
      var reads = 0;
      await pumpFailure(tester, readErrorNote: () {
        reads++;
        return note;
      });
      expect(
          tester
              .widget<Text>(find.descendant(
                  of: find.byKey(noteKey), matching: find.byType(Text)))
              .data,
          note);
      expect(find.text('เครือข่ายไม่พร้อม'), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(noteKey)).dy,
          lessThan(tester.getTopLeft(find.text('เครือข่ายไม่พร้อม')).dy));
      expect(reads, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no note leaves the error view as it was', (tester) async {
      await pumpFailure(tester);
      expect(find.byKey(noteKey), findsNothing);
      await pumpFailure(tester, readErrorNote: () => null);
      expect(find.byKey(noteKey), findsNothing);
      await pumpFailure(tester, readErrorNote: () => '  ');
      expect(find.byKey(noteKey), findsNothing);
      expect(find.text('ส่งโพสต์ไม่สำเร็จ'), findsOneWidget);
      expect(find.text('เครือข่ายไม่พร้อม'), findsOneWidget);
    });
  });
  group('done note', () {
    const note = 'ปรับสีวิดีโอ HDR นี้ไม่สำเร็จ โพสต์อาจดูซีดกว่าคลิปต้นฉบับ';
    const noteKey = ValueKey('publish-flow-done-note');
    const post = QueuedPostResult(
      id: 'post-done-note',
      videoS3Key: 'uploads/video.mp4',
      platforms: ['INSTAGRAM_REELS'],
      status: 'QUEUED',
    );

    Future<void> pumpDone(WidgetTester tester,
        {String? Function()? readDoneNote, Locale? locale}) async {
      await tester.pumpWidget(MaterialApp(
          locale: locale,
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: locale == null
              ? null
              : const [
                  PostDeeLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
          home: PublishFlowScreen(
            platforms: const [SocialPlatform.instagramReels],
            isScheduled: false,
            readDoneNote: readDoneNote,
            publish: (_) async => post,
          )));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    }

    testWidgets('a supplied note shows between the result and the actions',
        (tester) async {
      var reads = 0;
      await pumpDone(tester, readDoneNote: () {
        reads++;
        return note;
      });
      final shown = find.descendant(
          of: find.byKey(noteKey), matching: findDisplayText(note));
      expect(shown, findsOneWidget);
      expect(reads, greaterThan(0));
      // Under the result line, above the finish button, in the warning tone.
      expect(tester.getTopLeft(find.byKey(noteKey)).dy,
          greaterThan(tester.getTopLeft(find.text('PostDee รับโพสต์แล้ว')).dy));
      expect(
          tester.getTopLeft(find.byKey(noteKey)).dy,
          lessThan(tester
              .getTopLeft(find.byKey(const ValueKey('publish-flow-finish')))
              .dy));
      final icon = tester.widget<Icon>(find.descendant(
          of: find.byKey(noteKey), matching: find.byType(Icon)));
      expect(icon.color, AppTheme.warning);
      expect(find.byKey(const ValueKey('publish-flow-success-mark')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no note leaves the done view as it was', (tester) async {
      await pumpDone(tester);
      expect(find.byKey(noteKey), findsNothing);
      await pumpDone(tester, readDoneNote: () => null);
      expect(find.byKey(noteKey), findsNothing);
      await pumpDone(tester, readDoneNote: () => '  ');
      expect(find.byKey(noteKey), findsNothing);
      expect(find.text('PostDee รับโพสต์แล้ว'), findsOneWidget);
    });

    testWidgets('the note is localized on the done view', (tester) async {
      await pumpDone(tester,
          readDoneNote: () => note, locale: const Locale('en'));
      expect(
          find.descendant(
              of: find.byKey(noteKey),
              matching: findDisplayText(
                  'The colors of this HDR video could not be adjusted, so the post may look paler than the original clip.')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
  group('cancel before the post request', () {
    const acceptedPost = QueuedPostResult(
      id: 'post-kept-sending',
      videoS3Key: 'uploads/video.mp4',
      platforms: ['TIKTOK'],
      status: 'QUEUED',
    );
    final cancelButton = find.byKey(const ValueKey('publish-flow-cancel'));
    final posting = find.byKey(const ValueKey('publish-flow-posting'));
    final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
    Finder inSheet(String text) =>
        find.descendant(of: sheet, matching: find.text(text));
    const availableNotice =
        'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์';
    const committedNotice =
        'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ เปิดหน้านี้ไว้จนเสร็จ';
    const committedBack =
        'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณารอจนเสร็จ';

    // The publishing view loops its activity motion, so wait by time.
    Future<void> wait(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
    }

    Future<List<PublishFlowAction?>> open(
        WidgetTester tester, PublishFlowScreen screen) async {
      final results = <PublishFlowAction?>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.of(context)
                  .push<PublishFlowAction>(
                      MaterialPageRoute(builder: (_) => screen))
                  .then(results.add),
              child: const Text('เปิดการส่งทดสอบ'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('เปิดการส่งทดสอบ'));
      await wait(tester);
      return results;
    }

    testWidgets('confirming Cancel stops before the post request and leaves',
        (tester) async {
      final cancellation = PublishCancellation();
      final step = Completer<void>();
      var postRequests = 0;
      final results = await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            await step.future;
            if (!cancellation.commit()) return null;
            postRequests++;
            return acceptedPost;
          },
        ),
      );

      expect(posting, findsOneWidget);
      expect(cancelButton, findsOneWidget);
      expect(find.text(availableNotice), findsOneWidget);

      await tester.tap(cancelButton);
      await wait(tester);
      expect(inSheet('ยกเลิกการส่งโพสต์นี้ไหม'), findsOneWidget);
      expect(
          inSheet(
              'ระบบจะหยุดก่อนสร้างโพสต์ ร่างยังอยู่ในเครื่อง ส่งใหม่ได้ภายหลัง'),
          findsOneWidget);
      await tester.tap(inSheet('ยกเลิกการส่ง'));
      await wait(tester);

      expect(sheet, findsNothing);
      expect(cancellation.isRequested, isTrue);
      expect(posting, findsOneWidget,
          reason: 'The screen waits for the work to reach a safe stop.');
      expect(find.text('กำลังยกเลิก…'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(cancelButton).onPressed, isNull);
      expect(find.text('กำลังหยุดการส่ง ร่างยังอยู่ในเครื่อง'), findsOneWidget);

      step.complete();
      await wait(tester);

      expect(postRequests, 0);
      expect(posting, findsNothing);
      expect(results, [null]);
      expect(posting, findsNothing);
    });

    testWidgets('Keep sending closes the question and the post goes on',
        (tester) async {
      final cancellation = PublishCancellation();
      final step = Completer<void>();
      final results = await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            await step.future;
            return cancellation.commit() ? acceptedPost : null;
          },
        ),
      );

      await tester.tap(cancelButton);
      await wait(tester);
      await tester.tap(inSheet('ส่งโพสต์ต่อ'));
      await wait(tester);

      expect(sheet, findsNothing);
      expect(cancellation.isRequested, isFalse);
      expect(tester.widget<OutlinedButton>(cancelButton).onPressed, isNotNull);

      step.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets(
        'a clip set offers Cancel again after each part and asks about the set',
        (tester) async {
      final cancellation = PublishCancellation();
      final firstAccepted = Completer<void>();
      final secondUpload = Completer<void>();
      var postRequests = 0;
      final results = await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          readSetResult: () => const PublishFlowSetResult(
              title: 'ชุดคลิป', body: '', parts: []),
          publish: (_) async {
            // Part 1: its post request runs, then it is received.
            expect(cancellation.commit(), isTrue);
            postRequests++;
            await firstAccepted.future;
            cancellation.reopen();
            // Part 2 uploads; the member may stop it before its request.
            await secondUpload.future;
            if (!cancellation.commit()) return null;
            postRequests++;
            return acceptedPost;
          },
        ),
      );
      expect(cancellation.isCommitted, isTrue);
      expect(cancelButton, findsNothing);

      firstAccepted.complete();
      await wait(tester);
      expect(cancellation.isCommitted, isFalse);
      expect(cancelButton, findsOneWidget);
      expect(find.text(availableNotice), findsOneWidget);

      await tester.tap(cancelButton);
      await wait(tester);
      expect(inSheet('ยกเลิกการส่งชุดคลิปนี้ไหม'), findsOneWidget);
      expect(
          inSheet('ตอนที่ PostDee รับแล้วจะโพสต์ตามเดิม ตอนที่เหลือจะหยุด '
              'และยังอยู่ในชุดคลิปให้แก้แล้วส่งใหม่ได้'),
          findsOneWidget);
      await tester.tap(inSheet('ยกเลิกการส่ง'));
      await wait(tester);
      expect(cancellation.isRequested, isTrue);

      // A confirmed Cancel stays; reopening never takes it back.
      cancellation.reopen();
      expect(cancellation.isRequested, isTrue);

      secondUpload.complete();
      await wait(tester);
      expect(postRequests, 1);
      expect(results, [null]);
    });

    testWidgets('reopen leaves a request that has not committed as it was',
        (tester) async {
      final cancellation = PublishCancellation();
      cancellation.reopen();
      expect(cancellation.isCommitted, isFalse);
      expect(cancellation.isRequested, isFalse);
      expect(cancellation.commit(), isTrue);
      cancellation.reopen();
      expect(cancellation.isCommitted, isFalse);
      expect(cancellation.commit(), isTrue);
      expect(cancellation.isCommitted, isTrue);
    });

    testWidgets('Cancel leaves once the post request starts and Back explains',
        (tester) async {
      final cancellation = PublishCancellation();
      final checked = Completer<void>();
      final accepted = Completer<QueuedPostResult?>();
      await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            await checked.future;
            expect(cancellation.commit(), isTrue);
            return accepted.future;
          },
        ),
      );
      expect(cancelButton, findsOneWidget);

      checked.complete();
      await wait(tester);
      expect(cancellation.isCommitted, isTrue);
      expect(cancelButton, findsNothing);
      expect(find.text(committedNotice), findsOneWidget);

      await tester.binding.handlePopRoute();
      await wait(tester);
      expect(posting, findsOneWidget);
      expect(sheet, findsNothing);
      expect(find.text(committedBack), findsOneWidget);

      accepted.complete(acceptedPost);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    });

    testWidgets('Back asks first; a request that starts meanwhile is kept',
        (tester) async {
      final cancellation = PublishCancellation();
      final checked = Completer<void>();
      final accepted = Completer<QueuedPostResult?>();
      await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            await checked.future;
            if (!cancellation.commit()) return null;
            return accepted.future;
          },
        ),
      );

      await tester.binding.handlePopRoute();
      await wait(tester);
      expect(posting, findsOneWidget);
      expect(inSheet('ยกเลิกการส่งโพสต์นี้ไหม'), findsOneWidget);

      // The post request starts while the question is still open.
      checked.complete();
      await tester.pump();
      expect(cancellation.isCommitted, isTrue);
      await tester.tap(inSheet('ยกเลิกการส่ง'));
      await wait(tester);

      expect(cancellation.isRequested, isFalse);
      expect(find.text(committedBack), findsOneWidget);
      expect(posting, findsOneWidget);

      accepted.complete(acceptedPost);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
    });

    testWidgets('a result that lands under the question closes it',
        (tester) async {
      final cancellation = PublishCancellation();
      final step = Completer<void>();
      await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            await step.future;
            return cancellation.commit() ? acceptedPost : null;
          },
        ),
      );

      await tester.tap(cancelButton);
      await wait(tester);
      expect(sheet, findsOneWidget);

      step.complete();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(cancellation.isRequested, isFalse);
    });

    testWidgets('Try again starts a new attempt that can be cancelled',
        (tester) async {
      final cancellation = PublishCancellation();
      final retry = Completer<void>();
      var attempts = 0;
      final results = await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            attempts++;
            if (attempts == 1) {
              cancellation.commit();
              throw const ApiException('เครือข่ายไม่พร้อม');
            }
            await retry.future;
            return cancellation.commit() ? acceptedPost : null;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-error')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
      await wait(tester);
      expect(attempts, 2);
      expect(cancellation.isCommitted, isFalse);
      expect(tester.widget<OutlinedButton>(cancelButton).onPressed, isNotNull);

      await tester.tap(cancelButton);
      await wait(tester);
      await tester.tap(inSheet('ยกเลิกการส่ง'));
      await wait(tester);
      retry.complete();
      await wait(tester);
      expect(results, [null]);
      expect(posting, findsNothing);
    });

    testWidgets('a late error after Cancel still leaves without an error view',
        (tester) async {
      final haptics = recordHaptics(tester);
      final sounds = recordSounds(tester);
      final cancellation = PublishCancellation();
      final step = Completer<void>();
      final results = await open(
        tester,
        PublishFlowScreen(
          platforms: const [SocialPlatform.tiktok],
          isScheduled: false,
          cancellation: cancellation,
          publish: (_) async {
            await step.future;
            throw const ApiException('เครือข่ายไม่พร้อม');
          },
        ),
      );

      await tester.tap(cancelButton);
      await wait(tester);
      await tester.tap(inSheet('ยกเลิกการส่ง'));
      await wait(tester);
      step.complete();
      await wait(tester);

      expect(find.byKey(const ValueKey('publish-flow-error')), findsNothing);
      expect(results, [null]);
      expect(posting, findsNothing);
      // The member chose to stop, so nothing calls for attention.
      expect(haptics, isEmpty);
      expect(sounds, isEmpty);
    });

    testWidgets('Cancel fits at 393dp with 200 percent text', (tester) async {
      tester.view.physicalSize = const Size(393, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final operation = Completer<QueuedPostResult?>();
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: PublishFlowScreen(
              platforms: const [
                SocialPlatform.tiktok,
                SocialPlatform.youtubeShorts,
                SocialPlatform.instagramReels,
              ],
              isScheduled: false,
              cancellation: PublishCancellation(),
              publish: (_) => operation.future,
            ),
          ),
        ),
      ));
      await tester.pump();

      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(cancelButton, 200);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(cancelButton).height, greaterThanOrEqualTo(48));

      await tester.pumpWidget(const SizedBox.shrink());
      operation.complete(null);
      await tester.pump();
    });
  });
}
