import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_trim.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/video_trim_choice_sheet.dart';
import 'package:postdee_mobile/features/uploader/video_trim_screen.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;
import 'video_trim_screen_test.dart' show videoTrimTestPng;

final _rules = {
  for (final platform in [
    SocialPlatform.tiktok,
    SocialPlatform.youtubeShorts,
    SocialPlatform.facebookReels,
  ])
    platform:
        platformVideoDurationRule(platform, tikTokMaxDurationSeconds: 60)!,
};

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

/// Every piece of copy on screen: text, tooltips and screen-reader labels.
Set<String> _visibleCopy(WidgetTester tester) => {
      for (final widget in tester.widgetList<Text>(find.byType(Text)))
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? ''),
      for (final widget in tester.widgetList<Tooltip>(find.byType(Tooltip)))
        _plain(widget.message ?? ''),
      for (final widget in tester.widgetList<Semantics>(find.byType(Semantics)))
        if (widget.properties.label != null) _plain(widget.properties.label!),
    }..removeWhere((text) => text.trim().isEmpty);

/// Labels the Flutter framework adds to routes and sheets, outside the
/// app's own copy.
const _frameworkLabels = {'Scrim', 'Dialog'};

/// Copy that is data, not app wording: platform names and clock values.
bool _isData(String text) =>
    _frameworkLabels.contains(text) ||
    SocialPlatform.values.any((platform) =>
        text == platform.label || text == '${platform.label} logo') ||
    !RegExp(r'\p{L}', unicode: true).hasMatch(text);

void main() {
  late AuthSession previous;
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: 'trim-language-owner', idToken: 'trim-language-token'));
  });
  tearDown(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  test('every trim string has Vietnamese and Filipino with its placeholders',
      () {
    final placeholder = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');
    Set<String> names(String value) =>
        placeholder.allMatches(value).map((match) => match.group(1)!).toSet();
    expect(trimUiTranslations, isNotEmpty);
    for (final entry in trimUiTranslations.entries) {
      expect(names(entry.value.$1), names(entry.key), reason: entry.key);
      expect(names(entry.value.$2), names(entry.key), reason: entry.key);
      expect(entry.value.$1, isNot(entry.key), reason: entry.key);
      expect(entry.value.$2, isNot(entry.key), reason: entry.key);
    }
    expect(translatePostDeeEnglish('vi', 'Start 0:45.0 · End 2:14.5'),
        'Bắt đầu 0:45.0 · Kết thúc 2:14.5');
    expect(translatePostDeeEnglish('tl', 'TikTok accepts up to 1:00 min'),
        'Tumatanggap ang TikTok ng hanggang 1:00 min');
  });

  Future<void> pumpApp(WidgetTester tester, String code, Widget home,
      {double scale = 2}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(code),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: home,
    ));
    await tester.pumpAndSettle();
  }

  Future<Set<String>> sheetCopy(WidgetTester tester, String code) async {
    await pumpApp(
      tester,
      code,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showVideoTrimChoiceSheet(context,
                  sourceDurationSeconds: 252,
                  overLength: _rules,
                  fitting: const {SocialPlatform.instagramReels}),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: code);
    final copy = <String>{};
    final scrollable = find
        .descendant(
            of: find.byKey(const ValueKey('video-trim-choice-sheet')),
            matching: find.byType(Scrollable))
        .first;
    for (var i = 0; i < 6; i++) {
      copy.addAll(_visibleCopy(tester));
      await tester.drag(scrollable, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    copy.addAll(_visibleCopy(tester));
    expect(tester.takeException(), isNull, reason: code);
    // Close it, so the next language opens its own sheet instead of tapping
    // through this one.
    await tester.tap(find.byKey(const ValueKey('video-trim-choice-close')));
    await tester.pumpAndSettle();
    return copy..remove('open');
  }

  Future<Set<String>> screenCopy(WidgetTester tester, String code) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = PreviewEnglishPlatform()
      ..duration = const Duration(seconds: 252);
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    await pumpApp(
      tester,
      code,
      VideoTrimScreen(
        videoFile: File('trim-language.mp4'),
        sourceDurationSeconds: 252,
        rules: _rules,
        frameSource: (_, __) async => videoTrimTestPng,
      ),
    );
    expect(tester.takeException(), isNull, reason: code);
    final copy = <String>{};
    final scrollable = find
        .descendant(
            of: find.byKey(const ValueKey('video-trim-scroll')),
            matching: find.byType(Scrollable))
        .first;
    for (var i = 0; i < 8; i++) {
      copy.addAll(_visibleCopy(tester));
      await tester.drag(scrollable, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    copy.addAll(_visibleCopy(tester));
    // Turning off the shared part shows the channel chips and the problem-free
    // separate readouts as well.
    final toggle = find.byKey(const ValueKey('video-trim-same-range'));
    await tester.scrollUntilVisible(toggle, -200, scrollable: scrollable);
    await tester.pumpAndSettle();
    copy.addAll(_visibleCopy(tester));
    expect(tester.takeException(), isNull, reason: code);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {});
    await tester.pump();
    return copy;
  }

  for (final surface in ['sheet', 'screen']) {
    testWidgets('$surface: Thai and English render at 360 dp and 2x text',
        (tester) async {
      final thai = surface == 'sheet'
          ? await sheetCopy(tester, 'th')
          : await screenCopy(tester, 'th');
      final english = surface == 'sheet'
          ? await sheetCopy(tester, 'en')
          : await screenCopy(tester, 'en');
      expect(thai.where((text) => !_isData(text)), isNotEmpty);
      expect(english.where((text) => !_isData(text)), isNotEmpty);
      // Thai copy is not English copy.
      expect(
          thai.intersection(english).where((text) => !_isData(text)), isEmpty);
    });

    for (final code in ['vi', 'tl']) {
      testWidgets('$surface: $code has no untranslated English',
          (tester) async {
        final english = surface == 'sheet'
            ? await sheetCopy(tester, 'en')
            : await screenCopy(tester, 'en');
        final local = surface == 'sheet'
            ? await sheetCopy(tester, code)
            : await screenCopy(tester, code);
        final untranslated =
            local.intersection(english).where((text) => !_isData(text));
        expect(untranslated, isEmpty);
        for (final text in local) {
          // A rendered string that is still an English catalog entry would
          // translate to something else.
          expect(translatePostDeeEnglish(code, text), text, reason: text);
        }
      });
    }
  }
}
