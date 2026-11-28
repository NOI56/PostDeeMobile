import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_success_mark.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_group_review_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_send_art.dart';
import 'package:postdee_mobile/features/uploader/clip_group_submission.dart';
import 'package:postdee_mobile/features/uploader/clip_split_plan.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('clip-group-send-capture');
const _owner = 'send-art-owner';
final _now = DateTime.utc(2026, 11, 8, 10);

// ---------------------------------------------------------------- art only

List<String> _ids(int count) => [for (var i = 0; i < count; i++) 'c$i'];

Widget _artApp(Widget child, {bool reduceMotion = false, double width = 312}) =>
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Center(child: SizedBox(width: width, child: child)),
          ),
        ),
      ),
    );

Future<void> _pumpArt(
  WidgetTester tester, {
  int count = 4,
  Set<String> accepted = const {},
  String? active,
  double? fraction,
  bool reduceMotion = false,
  double width = 312,
}) =>
    tester.pumpWidget(_artApp(
      ClipGroupSendArt(
        clipIds: _ids(count),
        acceptedIds: accepted,
        activeId: active,
        fraction: fraction,
      ),
      reduceMotion: reduceMotion,
      width: width,
    ));

ClipGroupSendTile _tile(WidgetTester tester, int index) =>
    tester.widget<ClipGroupSendTile>(find.byKey(ClipGroupSendArt.tileKey(index)));

double _checkScale(WidgetTester tester, int index) => tester
    .widget<Transform>(find
        .ancestor(
            of: find.byKey(ClipGroupSendArt.checkKey(index)),
            matching: find.byType(Transform))
        .first)
    .transform
    .storage[0];

/// The first [MaterialApp] frame schedules one more frame of its own.
Future<void> _settleFirstFrame(WidgetTester tester) => tester.pump();

// ------------------------------------------------------------- screen setup

ClipGroupDraft _group({int count = 4, Set<int> accepted = const {}}) =>
    ClipGroupDraft(
      id: 'send-group',
      ownerUserId: _owner,
      sourceDraftId: 'source',
      title: 'Long video',
      sharedCaption: 'Seller caption',
      deliveryMode: ClipGroupDeliveryMode.immediate,
      createdAt: _now,
      updatedAt: _now,
      revision: 1,
      items: [
        for (var i = 0; i < count; i++)
          ClipGroupItem(
            draftId: 'p$i',
            index: i,
            sourceStartSeconds: i * 60.0,
            sourceEndSeconds: (i + 1) * 60.0,
            platformApiValues: const {'FACEBOOK_REELS'},
            acceptedPostId: accepted.contains(i) ? 'post-p$i' : null,
            acceptedPostStatus: accepted.contains(i) ? 'QUEUED' : null,
          ),
      ],
    );

ClipGroupDraft _accepted(ClipGroupDraft group, Iterable<int> indexes) =>
    group.copyWith(items: [
      for (final item in group.items)
        indexes.contains(item.index)
            ? item.copyWith(
                acceptedPostId: 'post-${item.draftId}',
                acceptedPostStatus: 'QUEUED')
            : item,
    ]);

class _Fixture {
  _Fixture(this.group);
  ClipGroupDraft group;
  final drafts = <String, PublishDraft>{};
  final gate = Completer<ClipGroupSubmissionResult>();
  void Function(ClipGroupSubmissionProgress)? report;
  bool dark = false;
  bool reduceMotion = false;

  void seed() {
    for (final item in group.items) {
      drafts[item.draftId] = PublishDraft(
          version: publishDraftManifestVersion,
          id: item.draftId,
          ownerUserId: _owner,
          submissionRequestId: 'submit-${item.draftId}',
          createdAt: _now,
          updatedAt: _now,
          videoPath: '/${item.draftId}.mp4',
          videoName: '${item.draftId}.mp4',
          videoSizeBytes: 20,
          caption: 'Seller caption',
          aiGuidance: '',
          watermarkEnabled: false,
          platformApiValues: item.platformApiValues,
          clipGroupId: group.id);
    }
  }

  static const _quota = SubscriptionStatusResult(
      userId: _owner,
      plan: 'PRO',
      status: 'ACTIVE',
      availablePostUnits: 200,
      remainingPostsThisMonth: 200,
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: false);

  Future<void> mount(WidgetTester tester) async {
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    await tester.pumpWidget(RepaintBoundary(
      key: _captureKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('th'),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate
        ],
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: ClipGroupReviewScreen(
          initialGroup: group,
          draftsById: drafts,
          ownerSession: PostDeeAuthSessionStore.instance.captureSession(),
          now: () => _now,
          loadSubscription: () async => _quota,
          loadPostQuota: () async => _quota,
          onSaveGroup: (proposed) async {
            group = proposed.copyWith(revision: group.revision + 1);
            return group;
          },
          onSaveCaption: (draft, caption) async => draft,
          onEditClip: (draft, section) async => draft,
          onReloadGroup: () async => group,
          onSubmit: (confirmed, progress) async {
            report = progress;
            return gate.future;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// Opens the confirm stage and starts the send, which then waits on [gate].
  Future<void> startSend(WidgetTester tester) async {
    for (final key in ['clip-group-next', 'clip-group-next']) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('clip-group-confirm')));
    await tester.pump();
    await tester.pump();
    expect(report, isNotNull);
  }

  Future<void> progress(
    WidgetTester tester, {
    required int item,
    required int completed,
    ClipGroupSubmissionStage stage = ClipGroupSubmissionStage.submitting,
    ClipGroupSubmissionActivity? activity,
    double? fraction,
  }) async {
    report!(ClipGroupSubmissionProgress(
        itemIndex: item,
        completed: completed,
        total: group.activeItems.length,
        stage: stage,
        itemDraftId: 'p$item',
        activity: activity,
        fraction: fraction));
    await tester.pump();
  }
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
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
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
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

Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 200 && tester.binding.hasScheduledFrame; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(tester.binding.hasScheduledFrame, isFalse);
}

void main() {
  setUp(() {
    AppTheme.applyThemeMode(ThemeMode.light);
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'send-art-token'));
    addTearDown(PostDeeAuthSessionStore.instance.clear);
  });
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('geometry', () {
    test('a few clips keep upright tiles, centred, with room for the ring',
        () {
      final g = clipGroupSendGeometry(312, 52, 4);
      expect(g.tileWidth, closeTo(52 * ClipGroupSendArt.tileAspect, 1e-9));
      expect(g.gap, ClipGroupSendArt.roomyGap);
      expect(g.ringSide, ClipGroupSendArt.ringOutset);
      expect(g.start, greaterThan(0));
      expect(g.left(3) + g.tileWidth + g.start, closeTo(312, 1e-9));
    });

    for (final count in [10, 30, maxClipSplitParts]) {
      test('$count clips shrink to one row inside the width', () {
        final g = clipGroupSendGeometry(312, 52, count);
        expect(g.left(0), greaterThanOrEqualTo(0));
        expect(g.left(count - 1) + g.tileWidth, lessThanOrEqualTo(312 + 1e-9));
        expect(g.tileWidth, greaterThanOrEqualTo(ClipGroupSendArt.minTileWidth));
        expect(g.tileWidth, lessThanOrEqualTo(52 * ClipGroupSendArt.tileAspect));
        expect(g.gap, greaterThan(0));
        // The ring stays inside the half gap, never over a neighbour.
        expect(g.ringSide, lessThanOrEqualTo(g.gap / 2 + 1e-9));
      });
    }

    test('the minimum tile wins over the gap in a very narrow row', () {
      final g = clipGroupSendGeometry(150, 52, maxClipSplitParts);
      expect(g.tileWidth, ClipGroupSendArt.minTileWidth);
      expect(g.left(maxClipSplitParts - 1) + g.tileWidth,
          lessThanOrEqualTo(150 + 1e-9));
    });
  });

  group('art', () {
    testWidgets(
        'a resumed set shows its accepted clips settled wherever they are, '
        'the active ring and the reported fill, with nothing moving',
        (tester) async {
      await _pumpArt(tester,
          count: 5, accepted: {'c1', 'c3'}, active: 'c0', fraction: .3);
      await _settleFirstFrame(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.getSize(find.byKey(ClipGroupSendArt.artKey)).height,
          ClipGroupSendArt.height);
      final tiles = [for (var i = 0; i < 5; i++) _tile(tester, i)];
      expect([for (final t in tiles) t.accepted],
          [false, true, false, true, false]);
      expect([for (final t in tiles) t.active],
          [true, false, false, false, false]);
      expect(tiles[0].fill, .3);
      expect(tiles[2].fill, 0);
      expect(tiles[4].fill, 0);
      expect(find.byKey(ClipGroupSendArt.checkKey(1)), findsOneWidget);
      expect(find.byKey(ClipGroupSendArt.checkKey(3)), findsOneWidget);
      expect(find.byKey(ClipGroupSendArt.checkKey(0)), findsNothing);
      expect(_checkScale(tester, 1), 1);
      expect(_checkScale(tester, 3), 1);
      // Tiles follow the set's order from left to right.
      final lefts = [
        for (var i = 0; i < 5; i++)
          tester.getTopLeft(find.byKey(ClipGroupSendArt.tileKey(i))).dx
      ];
      expect(lefts, orderedEquals([...lefts]..sort()));
      final tileSize = tester.getSize(find.byKey(ClipGroupSendArt.tileKey(0)));
      expect(tileSize.height, greaterThan(tileSize.width));
      expect(
          find.ancestor(
              of: find.byKey(ClipGroupSendArt.artKey),
              matching: find.byType(ExcludeSemantics)),
          findsWidgets);
    });

    testWidgets('the fill springs toward each report and never passes it',
        (tester) async {
      await _pumpArt(tester, active: 'c0', fraction: .2);
      await _settleFirstFrame(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _pumpArt(tester, active: 'c0', fraction: .6);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 32));
      final mid = _tile(tester, 0).fill;
      expect(mid, greaterThan(.2));
      expect(mid, lessThan(.6));
      for (var i = 0; i < 120 && tester.binding.hasScheduledFrame; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_tile(tester, 0).fill, lessThanOrEqualTo(.6));
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_tile(tester, 0).fill, .6);
    });

    testWidgets(
        'a step without a value holds the tile still; the next clip starts '
        'at its own value without sliding from the last one', (tester) async {
      await _pumpArt(tester, active: 'c0', fraction: .7);
      await _settleFirstFrame(tester);
      await _pumpArt(tester, active: 'c0');
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_tile(tester, 0).fill, .7);
      expect(_tile(tester, 0).active, isTrue);
      await _pumpArt(tester, accepted: {'c0'}, active: 'c1', fraction: .05);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_tile(tester, 1).fill, .05);
      expect(_tile(tester, 1).active, isTrue);
      expect(_tile(tester, 0).active, isFalse);
    });

    testWidgets('a clip turning accepted pops its check once', (tester) async {
      await _pumpArt(tester, active: 'c0', fraction: .95);
      await _settleFirstFrame(tester);
      await _pumpArt(tester, accepted: {'c0'});
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_checkScale(tester, 0), lessThan(1));
      expect(_tile(tester, 0).accepted, isTrue);
      await _drain(tester);
      expect(_checkScale(tester, 0), 1);
      // A later clip turning accepted does not replay the first one.
      await _pumpArt(tester, accepted: {'c0', 'c1'});
      await tester.pump(const Duration(milliseconds: 16));
      expect(_checkScale(tester, 0), 1);
      expect(_checkScale(tester, 1), lessThan(1));
      await _drain(tester);
    });

    testWidgets('reduced motion shows every change settled at once',
        (tester) async {
      await _pumpArt(tester, active: 'c0', fraction: .2, reduceMotion: true);
      await _settleFirstFrame(tester);
      await _pumpArt(tester, active: 'c0', fraction: .8, reduceMotion: true);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_tile(tester, 0).fill, .8);
      await _pumpArt(tester, accepted: {'c0'}, reduceMotion: true);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_checkScale(tester, 0), 1);
    });

    testWidgets(
        'the largest set fits one row at 360 dp without overflow; tiny tiles '
        'drop the check but stay solid', (tester) async {
      // 360 dp phone minus the footer's and the ground's padding.
      const width = 360.0 - 2 * AppTheme.spaceLg;
      await _pumpArt(tester,
          count: maxClipSplitParts,
          accepted: {for (var i = 0; i < 20; i++) 'c$i'},
          active: 'c20',
          fraction: .5,
          width: width);
      await _settleFirstFrame(tester);
      expect(tester.takeException(), isNull);
      final box = tester.getRect(find.byKey(ClipGroupSendArt.artKey));
      for (final i in [0, 20, maxClipSplitParts - 1]) {
        final rect = tester.getRect(find.byKey(ClipGroupSendArt.tileKey(i)));
        expect(rect.left, greaterThanOrEqualTo(box.left + AppTheme.spaceSm));
        expect(rect.right, lessThanOrEqualTo(box.right - AppTheme.spaceSm + 1e-6));
        expect(rect.width,
            greaterThanOrEqualTo(ClipGroupSendArt.minTileWidth));
      }
      expect(_tile(tester, 5).accepted, isTrue);
      expect(find.byKey(ClipGroupSendArt.checkKey(5)), findsNothing);
      expect(_tile(tester, 20).fill, .5);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('screen', () {
    testWidgets(
        'a measured value moves the active tile instead of the bar, the '
        'footer keeps its height, and the value is still read out',
        (tester) async {
      _phone(tester);
      final fixture = _Fixture(_group())..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      await fixture.progress(tester,
          item: 0,
          completed: 0,
          stage: ClipGroupSubmissionStage.checking,
          activity: ClipGroupSubmissionActivity.confirmingSettings);
      expect(find.byKey(ClipGroupSendArt.artKey), findsOneWidget);
      expect(find.byKey(const ValueKey('clip-group-stage-progress')),
          findsOneWidget);
      expect(
          tester
              .widget<LinearProgressIndicator>(
                  find.byKey(const ValueKey('clip-group-stage-progress')))
              .value,
          isNull);
      final footerTop =
          tester.getTopLeft(find.byKey(ClipGroupSendArt.artKey)).dy;
      final semantics = tester.ensureSemantics();
      await fixture.progress(tester,
          item: 0,
          completed: 0,
          activity: ClipGroupSubmissionActivity.uploadingVideo,
          fraction: .55);
      expect(find.byKey(const ValueKey('clip-group-stage-progress')),
          findsNothing);
      expect(tester.getTopLeft(find.byKey(ClipGroupSendArt.artKey)).dy,
          footerTop);
      expect(_tile(tester, 0).active, isTrue);
      // The tile springs from the empty start toward the report.
      expect(tester.binding.hasScheduledFrame, isTrue);
      await _drain(tester);
      expect(_tile(tester, 0).fill, .55);
      expect(
          tester
              .getSemantics(
                  find.byKey(const ValueKey('clip-group-progress-label')))
              .value,
          '55%');
      semantics.dispose();
      expect(find.text('PostDee รับแล้ว 0/4'), findsOneWidget);
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: fixture.group, completed: 0, remaining: 4));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'accepted reports mark their own tiles, including a resumed set whose '
        'accepted clip is not the first', (tester) async {
      _phone(tester);
      final fixture = _Fixture(_group(accepted: {2}))..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      await fixture.progress(tester,
          item: 0,
          completed: 1,
          activity: ClipGroupSubmissionActivity.preparingMedia,
          fraction: .3);
      expect(_tile(tester, 2).accepted, isTrue);
      expect(_checkScale(tester, 2), 1);
      expect(_tile(tester, 0).active, isTrue);
      await fixture.progress(tester,
          item: 0, completed: 2, stage: ClipGroupSubmissionStage.accepted);
      expect(_tile(tester, 0).accepted, isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_checkScale(tester, 0), lessThan(1));
      // The indeterminate bar keeps running for a step without a value, so
      // only the pop is waited out here.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_checkScale(tester, 0), closeTo(1, .01));
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: _accepted(fixture.group, [0, 2]), completed: 2, remaining: 2));
      await tester.pumpAndSettle();
      // A partly accepted result keeps today's static icons.
      expect(find.byType(PostDeeSuccessMark), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a set that just became fully accepted lands with the success mark '
        'once, in the static icon size', (tester) async {
      _phone(tester);
      final fixture = _Fixture(_group())..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: _accepted(fixture.group, [0, 1, 2, 3]),
          completed: 4,
          remaining: 0));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('clip-group-result')), findsOneWidget);
      expect(find.text('PostDee รับครบทั้งชุดแล้ว'), findsOneWidget);
      final mark = find.byKey(const ValueKey('clip-group-result-mark-p0'));
      expect(mark, findsOneWidget);
      expect(tester.getSize(mark), const Size.square(24));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opening a set that was already complete keeps static icons',
        (tester) async {
      _phone(tester);
      final fixture = _Fixture(_group(accepted: {0, 1, 2, 3}))..seed();
      await fixture.mount(tester);
      expect(find.byKey(const ValueKey('clip-group-result')), findsOneWidget);
      expect(find.byType(PostDeeSuccessMark), findsNothing);
      expect(find.byIcon(Icons.check_circle_outline), findsWidgets);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduced motion: the success mark is settled at once',
        (tester) async {
      _phone(tester);
      final fixture = _Fixture(_group())
        ..reduceMotion = true
        ..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: _accepted(fixture.group, [0, 1, 2, 3]),
          completed: 4,
          remaining: 0));
      await tester.pump();
      await tester.pump();
      expect(find.byType(PostDeeSuccessMark), findsWidgets);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('captures', () {
    Future<_Fixture> waitWithOneAccepted(WidgetTester tester,
        {bool dark = false, int count = 4}) async {
      _phone(tester);
      await _fonts(tester);
      final fixture = _Fixture(_group(count: count))
        ..dark = dark
        ..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      await fixture.progress(tester,
          item: 0,
          completed: 1,
          stage: ClipGroupSubmissionStage.accepted);
      await fixture.progress(tester,
          item: 1,
          completed: 1,
          activity: ClipGroupSubmissionActivity.uploadingVideo,
          fraction: .5);
      await _drain(tester);
      return fixture;
    }

    testWidgets('wait: one clip accepted, the next half filled',
        (tester) async {
      final fixture = await waitWithOneAccepted(tester);
      await _capture(tester, '1-wait-one-accepted-next-half');
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: fixture.group, completed: 1, remaining: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('wait: dark theme', (tester) async {
      final fixture = await waitWithOneAccepted(tester, dark: true);
      await _capture(tester, '4-wait-dark');
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: fixture.group, completed: 1, remaining: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('wait: long set', (tester) async {
      _phone(tester);
      await _fonts(tester);
      final fixture = _Fixture(_group(count: maxClipSplitParts))..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      for (var i = 0; i < 20; i++) {
        await fixture.progress(tester,
            item: i, completed: i + 1, stage: ClipGroupSubmissionStage.accepted);
      }
      await fixture.progress(tester,
          item: 20,
          completed: 20,
          activity: ClipGroupSubmissionActivity.preparingMedia,
          fraction: .3);
      await _drain(tester);
      await _capture(tester, '2-wait-long-set');
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: fixture.group, completed: 20, remaining: 44));
      await tester.pumpAndSettle();
    });

    testWidgets('result: the just-arrived success', (tester) async {
      _phone(tester);
      await _fonts(tester);
      final fixture = _Fixture(_group())..seed();
      await fixture.mount(tester);
      await fixture.startSend(tester);
      fixture.gate.complete(ClipGroupSubmissionResult(
          group: _accepted(fixture.group, [0, 1, 2, 3]),
          completed: 4,
          remaining: 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await _capture(tester, '3a-success-landing');
      await tester.pumpAndSettle();
      await _capture(tester, '3b-success-settled');
    });
  });
}
