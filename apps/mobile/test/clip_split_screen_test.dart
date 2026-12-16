import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/clip_split_localizations.dart';
import 'package:postdee_mobile/features/uploader/clip_split_plan.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';
import 'package:postdee_mobile/features/uploader/video_trim_screen.dart';
import 'package:postdee_mobile/features/uploader/video_trim_strip.dart';
import 'package:video_player/video_player.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;
import 'support/line_break_expectations.dart';

class _DelayedPlayPlatform extends PreviewEnglishPlatform {
  final playGate = Completer<void>();
  final commands = <String>[];

  @override
  Future<void> play(int playerId) async {
    await playGate.future;
    commands.add('play');
    await super.play(playerId);
  }

  @override
  Future<void> pause(int playerId) async {
    commands.add('pause');
    await super.pause(playerId);
  }
}

const _platforms = {
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
};

// A 1x1 PNG standing in for a still read from the clip.
final _still = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));

Finder _key(String value) => find.byKey(ValueKey(value));

final memoryImages = find.byWidgetPredicate(
    (widget) => widget is Image && widget.image is MemoryImage);

void main() {
  late AuthSession previous;
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: 'split-owner', idToken: 'split-token'));
  });
  tearDown(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
  });

  Future<void> mount(WidgetTester tester,
      {bool english = false,
      bool dark = false,
      double scale = 1,
      double duration = 270,
      bool direct = false,
      Set<SocialPlatform> platforms = _platforms,
      File? videoFile,
      int? videoWidth,
      int? videoHeight,
      VideoTrimFrameSource? frameSource,
      Future<void> Function(ClipSplitSegment)? preview,
      ValueChanged<ClipSplitPlan?>? onResult}) async {
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(english ? 'en' : 'th'),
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
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: Builder(
          builder: (context) => Scaffold(
                  body: Center(
                      child: FilledButton(
                onPressed: () async {
                  final plan = await Navigator.of(context)
                      .push<ClipSplitPlan>(MaterialPageRoute(
                          builder: (_) => ClipSplitScreen(
                                sourceDurationSeconds: duration,
                                videoName: 'คลิปสินค้าของฉัน.mp4',
                                initialPlatforms: platforms,
                                videoFile: videoFile,
                                videoWidth: videoWidth,
                                videoHeight: videoHeight,
                                frameSource: frameSource,
                                tikTokDirectPost: direct,
                                previewSegment: preview,
                              )));
                  onResult?.call(plan);
                },
                child: const Text('open'),
              )))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    final finder = _key(key);
    if (finder.evaluate().isEmpty) {
      final parts = _key('clip-split-parts-list');
      final scrollable = parts.evaluate().isNotEmpty
          ? find.descendant(of: parts, matching: find.byType(Scrollable)).first
          : find
              .descendant(
                  of: _key('clip-split-scroll'),
                  matching: find.byType(Scrollable))
              .first;
      await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openParts(WidgetTester tester, SocialPlatform platform) =>
      tap(tester, 'clip-split-channel-row-${platform.apiValue}');

  Future<void> closeParts(WidgetTester tester) =>
      tap(tester, 'clip-split-parts-close');

  Future<void> setChannel(WidgetTester tester, SocialPlatform platform) async {
    await tap(tester, 'clip-split-edit-channels');
    await tap(tester, 'clip-split-channel-${platform.apiValue}');
    await tap(tester, 'clip-split-channels-close');
  }

  Future<void> reveal(WidgetTester tester, String key) async {
    await tester.scrollUntilVisible(_key(key), 200,
        scrollable: find
            .descendant(
                of: _key('clip-split-scroll'),
                matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
  }

  VideoTrimStrip strip(WidgetTester tester) =>
      tester.widget<VideoTrimStrip>(_key('clip-split-range-strip'));

  // Calls the strip exactly as a drag would: it reports where the seller is
  // dragging to and the part screen clamps it.
  Future<void> requestStart(WidgetTester tester, double seconds) async {
    strip(tester).onStartChanged(seconds);
    await tester.pumpAndSettle();
  }

  Future<void> requestEnd(WidgetTester tester, double seconds) async {
    strip(tester).onEndChanged(seconds);
    await tester.pumpAndSettle();
  }

  (double, double) shown(WidgetTester tester) {
    final range = strip(tester).range;
    return (range.startSeconds, range.endSeconds);
  }

  testWidgets('shows what each channel gets then returns a plan in one tap',
      (tester) async {
    ClipSplitPlan? confirmed;
    await mount(tester, onResult: (result) => confirmed = result);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 7 เครดิตโพสต์'),
        findsOneWidget);
    expect(find.text('3 ตอน'), findsOneWidget);
    expect(find.text('2 ตอน'), findsOneWidget);
    expect(find.text('คลิปเต็ม'), findsNWidgets(2));
    expect(_key('clip-split-timeline-FACEBOOK_REELS'), findsOneWidget);
    expect(_key('clip-split-timeline-YOUTUBE_SHORTS'), findsOneWidget);
    expect(_key('clip-split-timeline-TIKTOK'), findsNothing);
    // The picked file's camera name is not a label.
    expect(find.textContaining('.mp4'), findsNothing);
    expect(confirmed, isNull);
    await tap(tester, 'clip-split-confirm');
    expect(confirmed?.totalPostUnits, 7);
    expect(confirmed?.groupedParts.length, 6);
    expect(find.text('open'), findsOneWidget);
  });

  for (final english in [false, true]) {
    testWidgets(
        'source summary says nothing posts yet (${english ? 'en' : 'th'})',
        (tester) async {
      await mount(tester, english: english, platforms: const {
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
      });
      expect(find.text(english ? 'Video length 4:30 min' : 'คลิปยาว 4:30 นาที'),
          findsOneWidget);
      expect(
          findDisplayText(english
              ? 'Your original is kept · Nothing posts until you confirm'
              : 'ต้นฉบับยังอยู่ครบ และยังไม่โพสต์จนกว่าคุณจะยืนยัน'),
          findsOneWidget);
      expect(find.text(english ? 'Split video' : 'แบ่งคลิป'), findsOneWidget);
      expect(
          findDisplayText(english
              ? 'Posting every part uses 3 post credits in total'
              : 'ถ้าโพสต์ครบทุกตอน ใช้รวม 3 เครดิตโพสต์'),
          findsOneWidget);
      final context = tester.element(find.byType(ClipSplitScreen));
      expect(
          clipSplitProblemText(context, ClipSplitPlanProblem.tooManyParts),
          english
              ? 'Up to $maxClipSplitParts parts. Choose a shorter video or fewer channels.'
              : 'แบ่งได้สูงสุด $maxClipSplitParts ตอน กรุณาเลือกคลิปที่สั้นลงหรือลดช่องทาง');
    });
  }

  testWidgets('the parts sheet previews a part and the switch shares parts',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    await mount(tester, preview: (segment) async => previews.add(segment));
    await openParts(tester, SocialPlatform.youtubeShorts);
    expect(_key('clip-split-parts-sheet'), findsOneWidget);
    expect(findDisplayText('0:00–2:15 · ยาว 2:15 นาที'), findsOneWidget);
    await tap(tester, 'clip-split-preview-0');
    expect(previews.single.startSeconds, 0);
    expect(previews.single.endSeconds, 135);
    await closeParts(tester);
    expect(findDisplayText('ทุกช่องทางแบ่ง 3 ตอนเท่ากัน'), findsOneWidget);
    await tap(tester, 'clip-split-same-parts');
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 12 เครดิตโพสต์'),
        findsOneWidget);
    expect(find.text('3 ตอน'), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('each part keeps its own chosen source range', (tester) async {
    final previews = <ClipSplitSegment>[];
    ClipSplitPlan? confirmed;
    await mount(tester,
        duration: 360,
        platforms: const {SocialPlatform.youtubeShorts},
        preview: (segment) async => previews.add(segment),
        onResult: (plan) => confirmed = plan);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    expect(_key('clip-split-range-dialog'), findsOneWidget);
    expect(findDisplayText('เลื่อนได้ในช่วง 0:00.0–3:00.0 ไม่ทับตอนอื่น'),
        findsOneWidget);
    await requestStart(tester, 5);
    await requestEnd(tester, 175);
    expect(shown(tester), (5, 175));
    await tap(tester, 'clip-split-range-save');
    expect(_key('clip-split-parts-sheet'), findsOneWidget);
    await tap(tester, 'clip-split-preview-0');
    await tap(tester, 'clip-split-preview-1');
    expect(previews.map((part) => (part.startSeconds, part.endSeconds)),
        [(5, 175), (180, 360)]);
    expect(findDisplayText('ช่วงที่เว้นไว้จะไม่รวมอยู่ในคลิปที่เตรียม'),
        findsOneWidget);
    await closeParts(tester);
    await tap(tester, 'clip-split-confirm');
    expect(
        confirmed!
            .channelPlanFor(SocialPlatform.youtubeShorts)
            .segments
            .map((part) => (part.startSeconds, part.endSeconds)),
        [(5, 175), (180, 360)]);
  });

  testWidgets('requests past a neighbour clamp and closing never moves a part',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    await mount(tester,
        duration: 360,
        platforms: const {SocialPlatform.youtubeShorts},
        preview: (segment) async => previews.add(segment));
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    await requestStart(tester, 10);
    await requestEnd(tester, 190);
    expect(shown(tester), (10, 180), reason: 'the next part starts at 3:00');
    await tap(tester, 'clip-split-range-cancel');
    expect(_key('clip-split-range-dialog'), findsNothing);
    await tap(tester, 'clip-split-preview-0');
    await tap(tester, 'clip-split-preview-1');
    expect(previews.map((part) => (part.startSeconds, part.endSeconds)),
        [(0, 180), (180, 360)]);
  });

  testWidgets('dragging the start handle stops at the previous part',
      (tester) async {
    await mount(tester,
        duration: 270.125, platforms: const {SocialPlatform.youtubeShorts});
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-1');
    expect(shown(tester), (135.0625, 270.125));
    await tester.drag(_key('video-trim-handle-start'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(shown(tester), (135.0625, 270.125));
    await tester.drag(_key('video-trim-handle-start'), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(shown(tester).$1, greaterThan(135.0625));
    expect(shown(tester).$2, 270.125);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'shared edits apply everywhere and keep compatible ranges on mode change',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    await mount(tester,
        duration: 360,
        platforms: const {
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
        },
        preview: (segment) async => previews.add(segment));
    await tap(tester, 'clip-split-same-parts');
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    expect(
        findDisplayText('ใช้ช่วงเวลานี้กับทุกช่องทางที่เลือก'), findsOneWidget);
    await requestStart(tester, 10);
    await requestEnd(tester, 170);
    await tap(tester, 'clip-split-range-save');
    await closeParts(tester);
    await openParts(tester, SocialPlatform.instagramReels);
    await tap(tester, 'clip-split-preview-0');
    expect((previews.last.startSeconds, previews.last.endSeconds), (10, 170));
    await closeParts(tester);
    await tap(tester, 'clip-split-same-parts');
    await reveal(tester, 'clip-split-ranges-reset-notice');
    expect(_key('clip-split-ranges-reset-notice'), findsOneWidget);
    expect(find.text('คลิปเต็ม'), findsOneWidget);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-preview-0');
    expect((previews.last.startSeconds, previews.last.endSeconds), (10, 170));
    await tap(tester, 'clip-split-reset-ranges');
    expect(_key('clip-split-reset-ranges'), findsNothing);
    await tap(tester, 'clip-split-preview-0');
    expect((previews.last.startSeconds, previews.last.endSeconds), (0, 180));
  });

  testWidgets('fractional parts show whole seconds at 320dp in English',
      (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previews = <ClipSplitSegment>[];
    ClipSplitPlan? confirmed;
    await mount(tester,
        english: true,
        dark: true,
        scale: 2,
        duration: 270.125,
        platforms: const {SocialPlatform.youtubeShorts},
        preview: (segment) async => previews.add(segment),
        onResult: (plan) => confirmed = plan);
    expect(find.text('Video length 4:30 min'), findsOneWidget);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    expect(find.text('Edit part 1 · YouTube Shorts'), findsOneWidget);
    await requestStart(tester, 10.125);
    await requestEnd(tester, 120.125);
    await tap(tester, 'clip-split-range-preview');
    expect((previews.single.startSeconds, previews.single.endSeconds),
        (10.125, 120.125));
    await tap(tester, 'clip-split-range-save');
    expect(findDisplayText('0:10–2:00 · 1:50 min long'), findsOneWidget);
    expect(find.textContaining('0:10.125'), findsNothing);
    await closeParts(tester);
    await tap(tester, 'clip-split-confirm');
    expect(confirmed!.channelPlans.single.segments.first.startSeconds, 10.125);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a channel that fits keeps the full original without a sheet',
      (tester) async {
    await mount(tester,
        duration: 90, platforms: const {SocialPlatform.instagramReels});
    expect(find.text('คลิปเต็ม'), findsOneWidget);
    expect(
        find.descendant(
            of: _key('clip-split-channel-row-INSTAGRAM_REELS'),
            matching: find.byType(InkWell)),
        findsNothing);
    await tester.tap(_key('clip-split-channel-row-INSTAGRAM_REELS'));
    await tester.pumpAndSettle();
    expect(_key('clip-split-parts-sheet'), findsNothing);
    expect(_key('clip-split-range-0'), findsNothing);
    expect(_key('clip-split-same-parts'), findsNothing);
  });

  testWidgets(
      'adding a compatible channel preserves ranges but a stricter shared plan resets explicitly',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    await mount(tester,
        duration: 360,
        platforms: const {SocialPlatform.youtubeShorts},
        preview: (segment) async => previews.add(segment));
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    await requestStart(tester, 5);
    await requestEnd(tester, 175);
    await tap(tester, 'clip-split-range-save');
    await closeParts(tester);
    await setChannel(tester, SocialPlatform.instagramReels);
    expect(_key('clip-split-channel-row-INSTAGRAM_REELS'), findsOneWidget);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-preview-0');
    expect((previews.last.startSeconds, previews.last.endSeconds), (5, 175));
    await closeParts(tester);
    await tap(tester, 'clip-split-same-parts');
    await setChannel(tester, SocialPlatform.facebookReels);
    await reveal(tester, 'clip-split-ranges-reset-notice');
    expect(_key('clip-split-ranges-reset-notice'), findsOneWidget);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-preview-0');
    expect((previews.last.startSeconds, previews.last.endSeconds), (0, 90));
  });

  testWidgets('a removed part is left out and undo brings it back',
      (tester) async {
    ClipSplitPlan? confirmed;
    await mount(tester, onResult: (plan) => confirmed = plan);
    await openParts(tester, SocialPlatform.facebookReels);
    expect(find.text('Facebook Reels · 3 ตอน'), findsOneWidget);
    expect(_key('clip-split-removed-part'), findsNothing);
    expect(find.byTooltip('ลบตอน 2'), findsOneWidget);
    await tap(tester, 'clip-split-remove-1');
    expect(find.text('Facebook Reels · 2 ตอน'), findsOneWidget);
    expect(findDisplayText('ลบตอน 2 แล้ว'), findsOneWidget);
    expect(findDisplayText('1:30–3:00 · ยาว 1:30 นาที'), findsNothing);
    expect(findDisplayText('3:00–4:30 · ยาว 1:30 นาที'), findsOneWidget);
    expect(findDisplayText('ช่วงที่เว้นไว้จะไม่รวมอยู่ในคลิปที่เตรียม'),
        findsOneWidget);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 6 เครดิตโพสต์'),
        findsOneWidget);
    await tap(tester, 'clip-split-undo-remove');
    expect(find.text('Facebook Reels · 3 ตอน'), findsOneWidget);
    expect(_key('clip-split-removed-part'), findsNothing);
    expect(_key('clip-split-reset-ranges'), findsNothing);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 7 เครดิตโพสต์'),
        findsOneWidget);
    await tap(tester, 'clip-split-remove-1');
    await closeParts(tester);
    // Undo belongs to the open sheet; reset still restores every part.
    await openParts(tester, SocialPlatform.facebookReels);
    expect(_key('clip-split-removed-part'), findsNothing);
    expect(_key('clip-split-reset-ranges'), findsOneWidget);
    await closeParts(tester);
    await tap(tester, 'clip-split-confirm');
    expect(
        confirmed!
            .channelPlanFor(SocialPlatform.facebookReels)
            .segments
            .map((part) => (part.startSeconds, part.endSeconds)),
        [(0, 90), (180, 270)]);
    expect(confirmed!.totalPostUnits, 6);
    expect(
        confirmed!.groupedParts
            .where((part) => part.startSeconds == 90 && part.endSeconds == 180),
        isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last part stays and can still be adjusted', (tester) async {
    ClipSplitPlan? confirmed;
    await mount(tester,
        duration: 360,
        platforms: const {SocialPlatform.youtubeShorts},
        onResult: (plan) => confirmed = plan);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-remove-0');
    expect(find.text('YouTube Shorts · 1 ตอน'), findsOneWidget);
    expect(_key('clip-split-remove-0'), findsNothing);
    expect(findDisplayText('3:00–6:00 · ยาว 3:00 นาที'), findsOneWidget);
    // The part may now move into the removed range.
    await tap(tester, 'clip-split-range-0');
    expect(findDisplayText('เลื่อนได้ในช่วง 0:00.0–6:00.0 ไม่ทับตอนอื่น'),
        findsOneWidget);
    await requestEnd(tester, 200);
    await requestStart(tester, 60);
    expect(shown(tester), (60, 200));
    await tap(tester, 'clip-split-range-save');
    expect(findDisplayText('1:00–3:20 · ยาว 2:20 นาที'), findsOneWidget);
    await closeParts(tester);
    expect(find.text('1 ตอน'), findsOneWidget);
    await tap(tester, 'clip-split-confirm');
    final part = confirmed!.groupedParts.single;
    expect((part.startSeconds, part.endSeconds), (60, 200));
    expect(part.isOriginal, isFalse);
    expect(confirmed!.totalPostUnits, 1);
  });

  testWidgets('with shared parts a removed part leaves every channel',
      (tester) async {
    ClipSplitPlan? confirmed;
    await mount(tester,
        duration: 360,
        platforms: const {
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
        },
        onResult: (plan) => confirmed = plan);
    await tap(tester, 'clip-split-same-parts');
    await openParts(tester, SocialPlatform.instagramReels);
    expect(find.byTooltip('ลบตอน 1 จากทุกช่องทาง'), findsOneWidget);
    await tap(tester, 'clip-split-remove-0');
    expect(findDisplayText('ลบตอน 1 จากทุกช่องทางแล้ว'), findsOneWidget);
    await closeParts(tester);
    expect(find.text('1 ตอน'), findsNWidgets(2));
    await tap(tester, 'clip-split-confirm');
    expect(confirmed!.groupedParts, hasLength(1));
    expect(confirmed!.groupedParts.single.platforms, {
      SocialPlatform.youtubeShorts,
      SocialPlatform.instagramReels,
    });
    expect(confirmed!.groupedParts.single.startSeconds, 180);
    expect(confirmed!.totalPostUnits, 2);
  });

  testWidgets('removing parts reads in English on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, english: true, dark: true, scale: 1.7);
    final hint = findDisplayText(
        'Tap a split channel to preview, adjust or remove its parts.');
    final scroll = find
        .descendant(
            of: _key('clip-split-scroll'), matching: find.byType(Scrollable))
        .first;
    for (var step = 0; step < 8 && hint.evaluate().isEmpty; step++) {
      await tester.drag(scroll, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(hint, findsOneWidget);
    await openParts(tester, SocialPlatform.facebookReels);
    expect(find.byTooltip('Remove part 3'), findsOneWidget);
    await tap(tester, 'clip-split-remove-2');
    expect(find.text('Facebook Reels · 2 parts'), findsOneWidget);
    expect(findDisplayText('Removed part 3'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('removing parts has Vietnamese and Filipino copy', () {
    for (final (english, vietnamese, filipino) in [
      (
        'Tap a split channel to preview, adjust or remove its parts.',
        'Chạm vào kênh được chia để xem trước, chỉnh hoặc xóa từng phần.',
        'I-tap ang hinating channel para i-preview, ayusin o alisin ang mga bahagi nito.'
      ),
      ('Remove part 2', 'Xóa phần 2', 'Alisin ang bahagi 2'),
      (
        'Remove part 2 from every channel',
        'Xóa phần 2 khỏi mọi kênh',
        'Alisin ang bahagi 2 sa lahat ng channel'
      ),
      ('Removed part 12', 'Đã xóa phần 12', 'Inalis ang bahagi 12'),
      (
        'Removed part 2 from every channel',
        'Đã xóa phần 2 khỏi mọi kênh',
        'Inalis ang bahagi 2 sa lahat ng channel'
      ),
      ('Undo', 'Hoàn tác', 'I-undo'),
    ]) {
      expect(translatePostDeeEnglish('vi', english), vietnamese);
      expect(translatePostDeeEnglish('tl', english), filipino);
    }
  });

  testWidgets('removing a channel takes it out of the plan', (tester) async {
    ClipSplitPlan? confirmed;
    await mount(tester, onResult: (plan) => confirmed = plan);
    await setChannel(tester, SocialPlatform.facebookReels);
    expect(_key('clip-split-channel-row-FACEBOOK_REELS'), findsNothing);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 4 เครดิตโพสต์'),
        findsOneWidget);
    await tap(tester, 'clip-split-confirm');
    expect(confirmed!.platforms, {
      SocialPlatform.youtubeShorts,
      SocialPlatform.tiktok,
      SocialPlatform.instagramReels,
    });
  });

  for (final duration in [180.000001, 180.0000005]) {
    testWidgets(
        'opening and saving an untouched $duration range preserves canonical microseconds',
        (tester) async {
      ClipSplitPlan? confirmed;
      final previews = <ClipSplitSegment>[];
      await mount(tester,
          duration: duration,
          platforms: const {SocialPlatform.youtubeShorts},
          preview: (segment) async => previews.add(segment),
          onResult: (plan) => confirmed = plan);
      final automatic = ClipSplitPlan.create(
          sourceDurationSeconds: duration,
          platforms: const {SocialPlatform.youtubeShorts});
      await openParts(tester, SocialPlatform.youtubeShorts);
      await tap(tester, 'clip-split-range-1');
      await tap(tester, 'clip-split-range-preview');
      expect((
        previews.single.startSeconds,
        previews.single.endSeconds
      ), (
        automatic.channelPlans.single.segments.last.startSeconds,
        automatic.channelPlans.single.segments.last.endSeconds
      ));
      await tap(tester, 'clip-split-range-save');
      await closeParts(tester);
      await tap(tester, 'clip-split-confirm');
      expect(
          confirmed!
              .channelPlanFor(SocialPlatform.youtubeShorts)
              .segments
              .map((part) => (part.startSeconds, part.endSeconds)),
          automatic
              .channelPlanFor(SocialPlatform.youtubeShorts)
              .segments
              .map((part) => (part.startSeconds, part.endSeconds)));
    });
  }

  testWidgets('moving one end preserves the other exact endpoint',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    ClipSplitPlan? confirmed;
    await mount(tester,
        duration: 270.125,
        platforms: const {SocialPlatform.youtubeShorts},
        preview: (segment) async => previews.add(segment),
        onResult: (plan) => confirmed = plan);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    await requestStart(tester, 10);
    await tap(tester, 'clip-split-range-preview');
    expect((previews.single.startSeconds, previews.single.endSeconds),
        (10, 135.0625));
    await tap(tester, 'clip-split-range-save');
    await closeParts(tester);
    await tap(tester, 'clip-split-confirm');
    expect(
        confirmed!.channelPlans.single.segments
            .map((part) => (part.startSeconds, part.endSeconds)),
        [(10, 135.0625), (135.0625, 270.125)]);
  });

  testWidgets('a start request respects the Reel minimum and keeps the end',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    await mount(tester,
        duration: 180.375,
        platforms: const {SocialPlatform.facebookReels},
        preview: (segment) async => previews.add(segment));
    await openParts(tester, SocialPlatform.facebookReels);
    await tap(tester, 'clip-split-range-1');
    expect(shown(tester), (60.125, 120.25));
    await requestStart(tester, 200);
    expect(shown(tester), (117.25, 120.25));
    await tap(tester, 'clip-split-range-save');
    expect(_key('clip-split-range-dialog'), findsNothing);
    await tap(tester, 'clip-split-preview-1');
    expect((previews.last.startSeconds, previews.last.endSeconds),
        (117.25, 120.25));
  });

  testWidgets(
      'a start request clamps to the Reel maximum before a looser neighbour',
      (tester) async {
    final previews = <ClipSplitSegment>[];
    await mount(tester,
        duration: 180.375,
        platforms: const {SocialPlatform.facebookReels},
        preview: (segment) async => previews.add(segment));
    await openParts(tester, SocialPlatform.facebookReels);
    await tap(tester, 'clip-split-range-0');
    await requestEnd(tester, 30);
    await tap(tester, 'clip-split-range-save');
    await tap(tester, 'clip-split-range-1');
    await requestStart(tester, 0);
    expect(shown(tester), (30.25, 120.25),
        reason: '30 would be clear of its neighbour but exceed 90 seconds');
    await tap(tester, 'clip-split-range-save');
    await tap(tester, 'clip-split-preview-1');
    expect((previews.last.startSeconds, previews.last.endSeconds),
        (30.25, 120.25));
  });

  testWidgets('nudge buttons move an end by one frame', (tester) async {
    await mount(tester,
        duration: 180.375, platforms: const {SocialPlatform.facebookReels});
    await openParts(tester, SocialPlatform.facebookReels);
    await tap(tester, 'clip-split-range-0');
    expect(
        tester.widget<IconButton>(_key('clip-split-range-end-later')).onPressed,
        isNull,
        reason: 'the end already touches the next part');
    await tap(tester, 'clip-split-range-end-earlier');
    expect(shown(tester), (0, 60.091667));
    await tap(tester, 'clip-split-range-start-later');
    expect(shown(tester), (0.033333, 60.091667));
  });

  testWidgets(
      'range preview locks saving and changed owners cannot apply edits',
      (tester) async {
    final gate = Completer<void>();
    await mount(tester,
        platforms: const {SocialPlatform.youtubeShorts},
        preview: (_) => gate.future);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-range-0');
    await tester.tap(_key('clip-split-range-preview'));
    await tester.pump();
    expect(tester.widget<FilledButton>(_key('clip-split-range-save')).onPressed,
        isNull);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'new-range-owner', idToken: 'new-range-token'));
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(_key('clip-split-range-save')).onPressed,
        isNull);
    await tap(tester, 'clip-split-range-cancel');
    await closeParts(tester);
    expect(tester.widget<FilledButton>(_key('clip-split-confirm')).onPressed,
        isNull);
  });

  testWidgets('unknown Direct TikTok cap stays out and cannot be added',
      (tester) async {
    await mount(tester, direct: true);
    expect(_key('clip-split-channel-row-TIKTOK'), findsOneWidget);
    expect(findDisplayText('รอตรวจสิทธิ์บัญชี TikTok'), findsOneWidget);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 6 เครดิตโพสต์'),
        findsOneWidget);
    await tap(tester, 'clip-split-edit-channels');
    final checkbox =
        tester.widget<CheckboxListTile>(_key('clip-split-channel-TIKTOK'));
    expect(checkbox.value, isFalse);
    expect(checkbox.onChanged, isNull);
  });

  testWidgets('English dark small phone and large text do not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester, english: true, dark: true, scale: 1.7);
    expect(find.text('Split into parts'), findsOneWidget);
    expect(findDisplayText('Posting every part uses 7 post credits in total'),
        findsOneWidget);
    await openParts(tester, SocialPlatform.facebookReels);
    expect(find.text('Facebook Reels · 3 parts'), findsOneWidget);
    await tap(tester, 'clip-split-range-2');
    expect(find.text('Edit part 3 · Facebook Reels'), findsOneWidget);
    await tap(tester, 'clip-split-range-cancel');
    await closeParts(tester);
    await tap(tester, 'clip-split-edit-channels');
    expect(_key('clip-split-channels-sheet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account change disables confirmation', (tester) async {
    await mount(tester);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'other-owner', idToken: 'other-token'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(_key('clip-split-confirm')).onPressed,
        isNull);
    expect(find.text('บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง'),
        findsOneWidget);
  });

  testWidgets('stills come from the clip and leave with the account',
      (tester) async {
    final reads = <int>[];
    await mount(tester, videoFile: File('owned-source.mp4'),
        frameSource: (video, frameTimeMs) async {
      reads.add(frameTimeMs);
      return _still;
    });
    await tester.pumpAndSettle();
    expect(reads, hasLength(9));
    expect(memoryImages, findsWidgets);
    await openParts(tester, SocialPlatform.facebookReels);
    expect(
        find.descendant(
            of: _key('clip-split-preview-2'), matching: memoryImages),
        findsOneWidget);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'still-owner-2', idToken: 'still-token-2'));
    await tester.pumpAndSettle();
    expect(memoryImages, findsNothing);
  });

  testWidgets(
      'real range preview seeks to the selected part and pauses at its end',
      (tester) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    final platform = PreviewEnglishPlatform()
      ..duration = const Duration(seconds: 270);
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    await mount(tester,
        videoFile: File('selected-source.mp4'),
        frameSource: (_, __) async => null);
    await openParts(tester, SocialPlatform.youtubeShorts);
    await tap(tester, 'clip-split-preview-1');
    expect(platform.seeks, [const Duration(seconds: 135)]);
    expect(platform.played, isEmpty);
    // Same full-screen look as the review preview, with the part's range.
    expect(_key('post-video-preview-immersive'), findsOneWidget);
    expect(_key('preview-tiktok-social-rail'), findsOneWidget);
    expect(find.text('ดูตัวอย่างตอนที่เลือก'), findsOneWidget);
    expect(_key('post-video-preview-subtitle'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    await tester.tap(find.byTooltip('เล่นตัวอย่าง'));
    await tester.pump();
    final pauses = platform.paused.length;
    platform.positions[1] = const Duration(seconds: 270);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(platform.played, [1]);
    expect(platform.paused.length, greaterThan(pauses));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {});
    await tester.pump();
    expect(platform.disposeCounts[1], 1);
  });

  group('part preview plays and seeks like every preview', () {
    // Owner, 2026-12-14: every preview must play and seek the same way.
    late VideoPlayerPlatform previousPlatform;
    late PreviewEnglishPlatform platform;
    setUp(() {
      previousPlatform = VideoPlayerPlatform.instance;
      platform = PreviewEnglishPlatform()
        ..duration = const Duration(seconds: 270);
      VideoPlayerPlatform.instance = platform;
    });
    tearDown(() => VideoPlayerPlatform.instance = previousPlatform);

    Future<void> openSecondPart(WidgetTester tester) async {
      await mount(tester,
          videoFile: File('selected-source.mp4'),
          frameSource: (_, __) async => null);
      await openParts(tester, SocialPlatform.youtubeShorts);
      await tap(tester, 'clip-split-preview-1');
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {});
      await tester.pump();
    }

    testWidgets('the seek bar counts from the part and moves within it',
        (tester) async {
      await openSecondPart(tester);
      final bar = _key('post-video-preview-seek');
      expect(bar, findsOneWidget);
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('2:15'), findsOneWidget);
      await tester.tap(bar);
      await tester.pumpAndSettle();
      // The middle of the second part: 2:15 + 1:07.5.
      expect(platform.seeks.last, const Duration(milliseconds: 202500));
      expect(find.text('1:07'), findsOneWidget);
      expect(platform.played, isEmpty);
      await tester.tap(find.byTooltip('เล่นตัวอย่าง'));
      await tester.pump();
      expect(platform.played, [1]);
      expect(platform.seeks.last, const Duration(milliseconds: 202500));
      await close(tester);
    });

    testWidgets('a call window on top still lets the part play',
        (tester) async {
      await openSecondPart(tester);
      tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(() => tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      await tester.pump();
      await tester.tap(find.byTooltip('เล่นตัวอย่าง'));
      await tester.pump();
      expect(platform.played, [1]);
      expect(find.byTooltip('หยุดตัวอย่าง'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a part that never moves after play explains the call',
        (tester) async {
      await openSecondPart(tester);
      await tester.tap(find.byTooltip('เล่นตัวอย่าง'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(
          find.text(
              'คลิปยังไม่เล่น ถ้ากำลังคุยสายอยู่ ให้วางสายแล้วกดเล่นอีกครั้ง'),
          findsOneWidget);
      expect(find.byTooltip('เล่นตัวอย่าง'), findsOneWidget);
      await close(tester);
    });
  });

  for (final known in const [true, false]) {
    testWidgets(
        known
            ? 'a part preview shows a squeezed clip in its real shape'
            : 'a part preview without a known size keeps the player shape',
        (tester) async {
      // Owner, 2026-12-12: a landscape game clip stored 1080 x 2400 in
      // non-square pixels showed narrow. The player reports the stored size.
      final previousPlatform = VideoPlayerPlatform.instance;
      final platform = PreviewEnglishPlatform()
        ..duration = const Duration(seconds: 270)
        ..size = const Size(1080, 2400);
      VideoPlayerPlatform.instance = platform;
      addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
      await mount(tester,
          videoFile: File('game-source.mp4'),
          videoWidth: known ? 5333 : null,
          videoHeight: known ? 2400 : null,
          frameSource: (_, __) async => null);
      await openParts(tester, SocialPlatform.youtubeShorts);
      await tap(tester, 'clip-split-preview-0');
      final player = tester.getRect(find.byType(VideoPlayer));
      expect(player.width / player.height,
          closeTo(known ? 5333 / 2400 : 1080 / 2400, 0.01));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {});
      await tester.pump();
    });
  }

  testWidgets('account change removes the source frame from range preview',
      (tester) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    final platform = PreviewEnglishPlatform()
      ..duration = const Duration(seconds: 270);
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    await mount(tester,
        videoFile: File('owned-source.mp4'),
        frameSource: (_, __) async => null);
    await openParts(tester, SocialPlatform.facebookReels);
    await tap(tester, 'clip-split-preview-0');
    expect(_key('preview-english-player-1'), findsOneWidget);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'different-owner', idToken: 'different-token'));
    await tester.pump();
    expect(_key('preview-english-player-1'), findsNothing);
    expect(platform.paused, isNotEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {});
    await tester.pump();
  });

  testWidgets('a delayed native play is paused again after account change',
      (tester) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    final platform = _DelayedPlayPlatform()
      ..duration = const Duration(seconds: 270);
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    await mount(tester,
        videoFile: File('owned-source.mp4'),
        frameSource: (_, __) async => null);
    await openParts(tester, SocialPlatform.facebookReels);
    await tap(tester, 'clip-split-preview-0');
    await tester.tap(find.byTooltip('เล่นตัวอย่าง'));
    await tester.pump();
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'new-owner', idToken: 'new-token'));
    await tester.pump();
    platform.playGate.complete();
    await tester.pumpAndSettle();
    expect(platform.commands.last, 'pause');
    expect(platform.commands, contains('play'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {});
    await tester.pump();
  });
}
