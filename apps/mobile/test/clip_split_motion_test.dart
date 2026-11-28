import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/clip_split_plan.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';
import 'package:postdee_mobile/features/uploader/video_trim_strip.dart';

import 'support/line_break_expectations.dart';

const _pairedChannels = {
  SocialPlatform.youtubeShorts,
  SocialPlatform.tiktok,
};

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _mount(
  WidgetTester tester, {
  double duration = 360,
  Set<SocialPlatform> platforms = _pairedChannels,
  bool reducedMotion = false,
  bool dark = false,
  bool english = false,
  double width = 430,
  double scale = 1,
  Future<void> Function(ClipSplitSegment)? preview,
  ValueChanged<ClipSplitPlan?>? onResult,
}) async {
  tester.view.physicalSize = Size(width, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  await tester.pumpWidget(MaterialApp(
    locale: Locale(english ? 'en' : 'th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reducedMotion,
        textScaler: TextScaler.linear(scale),
      ),
      child: child!,
    ),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () async {
              final plan = await Navigator.of(context).push<ClipSplitPlan>(
                MaterialPageRoute(
                  builder: (_) => ClipSplitScreen(
                    sourceDurationSeconds: duration,
                    videoName: 'สินค้าของฉัน.mp4',
                    initialPlatforms: platforms,
                    tikTokDirectPost: platforms.contains(SocialPlatform.tiktok),
                    tikTokMaxDurationSeconds: 180,
                    previewSegment: preview,
                  ),
                ),
              );
              onResult?.call(plan);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, String key) async {
  final target = _key(key);
  if (target.evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: _key('clip-split-scroll'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(target, 180, scrollable: scrollable);
  }
  await tester.ensureVisible(target);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await _reveal(tester, key);
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

// Keep each interaction within the preceding selection's transition. The
// controls must represent the current plan even before its decoration settles.
Future<void> _tapDuringMotion(WidgetTester tester, String key) async {
  await _reveal(tester, key);
  expect(_key(key), findsOneWidget);
  await tester.tap(_key(key));
  await tester.pump(const Duration(milliseconds: 16));
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    final previousMode =
        AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
    sessions.signIn(AuthSession.authenticated(
        userId: 'split-motion-owner', idToken: 'split-motion-token'));
    addTearDown(() {
      previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
      AppTheme.applyThemeMode(previousMode);
    });
  });

  Future<void> openParts(WidgetTester tester, SocialPlatform platform) =>
      _tap(tester, 'clip-split-channel-row-${platform.apiValue}');

  Future<void> closeParts(WidgetTester tester) =>
      _tap(tester, 'clip-split-parts-close');

  testWidgets('each split channel shows its parts as a slim bar',
      (tester) async {
    await _mount(tester, platforms: const {SocialPlatform.youtubeShorts});
    expect(_key('clip-split-timeline-YOUTUBE_SHORTS'), findsOneWidget);
    expect(find.text('2 ตอน'), findsOneWidget);
    await openParts(tester, SocialPlatform.youtubeShorts);
    expect(findDisplayText('0:00–3:00 · ยาว 3:00 นาที'), findsOneWidget);
    expect(findDisplayText('3:00–6:00 · ยาว 3:00 นาที'), findsOneWidget);
    expect(_key('clip-split-range-0'), findsOneWidget);
    expect(_key('clip-split-range-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'rapid switch changes retain exact edited ranges without duplicate '
      'controls or unsolicited previews', (tester) async {
    final previews = <ClipSplitSegment>[];
    ClipSplitPlan? confirmed;
    await _mount(tester,
        preview: (part) async => previews.add(part),
        onResult: (plan) => confirmed = plan);
    await _tap(tester, 'clip-split-same-parts');
    await openParts(tester, SocialPlatform.youtubeShorts);
    await _tap(tester, 'clip-split-range-0');
    final strip = tester.widget<VideoTrimStrip>(_key('clip-split-range-strip'));
    strip.onStartChanged(5.125);
    await tester.pump();
    tester
        .widget<VideoTrimStrip>(_key('clip-split-range-strip'))
        .onEndChanged(175.125);
    await tester.pump();
    await _tap(tester, 'clip-split-range-save');
    await closeParts(tester);

    for (var index = 0; index < 6; index++) {
      await _tapDuringMotion(tester, 'clip-split-same-parts');
    }
    await tester.pumpAndSettle();
    await openParts(tester, SocialPlatform.youtubeShorts);
    expect(_key('clip-split-preview-0'), findsOneWidget);
    expect(_key('clip-split-preview-1'), findsOneWidget);
    expect(_key('clip-split-range-0'), findsOneWidget);
    expect(_key('clip-split-range-1'), findsOneWidget);
    expect(previews, isEmpty);
    await _tapDuringMotion(tester, 'clip-split-preview-0');
    expect(previews, hasLength(1));
    expect((previews.single.startSeconds, previews.single.endSeconds),
        (5.125, 175.125));
    await tester.pumpAndSettle();
    await closeParts(tester);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 4 เครดิตโพสต์'),
        findsOneWidget);

    expect(confirmed, isNull);
    await _tap(tester, 'clip-split-confirm');
    expect(confirmed!.totalPostUnits, 4);
    expect(confirmed!.groupedParts, hasLength(2));
    for (final channel in confirmed!.channelPlans) {
      expect(
          channel.segments.map((part) => (part.startSeconds, part.endSeconds)),
          [(5.125, 175.125), (180, 360)]);
    }
    expect(previews, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'reduced motion permits immediate selection and locks duplicate preview '
      'until the current preview completes', (tester) async {
    final gate = Completer<void>();
    final previews = <ClipSplitSegment>[];
    ClipSplitPlan? confirmed;
    await _mount(tester,
        english: true,
        reducedMotion: true,
        preview: (part) {
          previews.add(part);
          return gate.future;
        },
        onResult: (plan) => confirmed = plan);
    await _tapDuringMotion(tester, 'clip-split-same-parts');
    await openParts(tester, SocialPlatform.tiktok);
    await tester.tap(_key('clip-split-preview-0'));
    await tester.pump();
    await tester.tap(_key('clip-split-preview-0'));
    await tester.pump();
    expect(previews, hasLength(1));
    expect(_key('clip-split-preview-0'), findsOneWidget);
    expect(tester.widget<FilledButton>(_key('clip-split-confirm')).onPressed,
        isNull);
    gate.complete();
    await tester.pump();
    await closeParts(tester);
    await _tap(tester, 'clip-split-confirm');
    expect(confirmed!.totalPostUnits, 4);
    expect(confirmed!.mode, ClipSplitMode.sameParts);
    expect(previews, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '64 parts remain scrollable with correct units at 320dp dark large text',
      (tester) async {
    ClipSplitPlan? confirmed;
    final previews = <ClipSplitSegment>[];
    await _mount(tester,
        duration: 90 * maxClipSplitParts.toDouble(),
        platforms: const {SocialPlatform.facebookReels},
        dark: true,
        width: 320,
        scale: 1.7,
        preview: (part) async => previews.add(part),
        onResult: (plan) => confirmed = plan);
    expect(findDisplayText('ถ้าโพสต์ครบทุกตอน ใช้รวม 64 เครดิตโพสต์'),
        findsOneWidget);
    await openParts(tester, SocialPlatform.facebookReels);
    expect(_key('clip-split-parts-sheet'), findsOneWidget);
    await tester.scrollUntilVisible(_key('clip-split-preview-63'), 600,
        maxScrolls: 200,
        scrollable: find
            .descendant(
                of: _key('clip-split-parts-list'),
                matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    expect(_key('clip-split-preview-63'), findsOneWidget);
    expect(_key('clip-split-range-63'), findsOneWidget);
    await tester.tap(_key('clip-split-preview-63'));
    await tester.pumpAndSettle();
    expect((previews.single.startSeconds, previews.single.endSeconds),
        (5670, 5760));
    await closeParts(tester);
    final confirmBounds = tester.getRect(_key('clip-split-confirm'));
    expect(confirmBounds.left, greaterThanOrEqualTo(0));
    expect(confirmBounds.right, lessThanOrEqualTo(320));
    expect(confirmBounds.bottom, lessThanOrEqualTo(1100));
    expect(tester.takeException(), isNull);
    await _tap(tester, 'clip-split-confirm');
    expect(confirmed!.totalPostUnits, 64);
    expect(confirmed!.groupedParts, hasLength(64));
    expect(
        confirmed!.channelPlans.single.platform, SocialPlatform.facebookReels);
    expect(confirmed!.channelPlans.single.segments.last.endSeconds, 5760);
    expect(tester.takeException(), isNull);
  });
}
