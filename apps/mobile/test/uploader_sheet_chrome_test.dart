import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/models/caption_language.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'uploader_caption_english_test.dart';
import 'uploader_channels_english_test.dart';
import 'uploader_video_english_test.dart' show tapVideoEnglishControl;

Finder _key(String key) => find.byKey(ValueKey(key));

/// The newest sheet on screen uses the app surface, the drag handle and,
/// when [title] is given, the shared header (or the uploader's keyed,
/// unclamped version of it) with that title.
void _expectStandardSheet(WidgetTester tester, {String? title}) {
  final sheets = find.byType(BottomSheet);
  expect(sheets, findsWidgets);
  final sheet = tester.widgetList<BottomSheet>(sheets).last;
  expect(sheet.showDragHandle, isTrue);
  expect(sheet.backgroundColor, AppTheme.glass);
  if (title != null) {
    expect(
        find.descendant(
            of: sheets.last,
            matching: find.byWidgetPredicate((widget) =>
                (widget is PostDeeSheetHeader && widget.title == title) ||
                (widget is PostDeeSheetHeader && widget.title == title))),
        findsOneWidget);
  }
}

Future<void> _mountCaption(
    WidgetTester tester, CaptionEnglishFixture fixture) async {
  addTearDown(fixture.dispose);
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await fixture.mount(tester);
}

Future<void> _type(WidgetTester tester, String text,
    {String key = 'uploader-caption-field'}) async {
  final field = _key(key);
  await revealCaptionEnglishControl(tester, field);
  await tester.enterText(field, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(_key(key)).controller!.text;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: captionEnglishOwner, idToken: 'sheet-chrome'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'AI settings, writing style and caption language open on the standard '
      'sheet and keep their results', (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mountCaption(tester, fixture);

    await openCaptionSettings(tester);
    _expectStandardSheet(tester, title: 'AI caption settings');

    // Writing style: a nested sheet with the shared header; Cancel keeps the
    // saved style.
    await tapCaptionEnglishControl(tester, 'uploader-ai-style-button');
    expect(_key('uploader-ai-style-sheet'), findsOneWidget);
    _expectStandardSheet(tester, title: 'Writing style');
    final styleClose = find.descendant(
        of: _key('uploader-ai-style-sheet'), matching: find.byTooltip('Close'));
    expect(styleClose, findsOneWidget);
    await tester.tap(styleClose);
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-style-sheet'), findsNothing);
    expect(_key('uploader-ai-settings-sheet'), findsOneWidget);
    expect(fixture.styles.saves, isEmpty);

    // Caption language: still returns the chosen code to the field.
    await tapCaptionEnglishControl(tester, 'uploader-caption-language');
    expect(_key('caption-language-sheet'), findsOneWidget);
    _expectStandardSheet(tester, title: 'Choose caption language');
    await tester.enterText(_key('caption-language-search'), 'Russian');
    await tester.pumpAndSettle();
    await tester.tap(_key('caption-language-option-ru'));
    await tester.pumpAndSettle();
    expect(_key('caption-language-sheet'), findsNothing);
    expect(
        find.descendant(
            of: _key('uploader-caption-language'),
            matching: find.text(captionOutputLanguageDetails('ru')!.nativeName)),
        findsOneWidget);

    await tester.tap(_key('uploader-ai-settings-close'));
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-settings-sheet'), findsNothing);
    expect(fixture.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared caption choices open on the standard sheet',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mountCaption(tester, fixture);
    await _type(tester, 'Original manual caption');
    await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');
    expect(_key('uploader-shared-ai-preview'), findsOneWidget);
    _expectStandardSheet(tester, title: 'Choose a caption');
    expect(find.byTooltip('Back to writing'), findsOneWidget);

    // Closing still returns nothing, so the typed caption stays.
    await tester.tap(_key('uploader-shared-ai-close'));
    await tester.pumpAndSettle();
    expect(_key('uploader-shared-ai-preview'), findsNothing);
    expect(_fieldText(tester, 'uploader-caption-field'),
        'Original manual caption');
    expect(fixture.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AI channel targets and per-channel results open on the standard sheet',
      (tester) async {
    final base = captionEnglishResult();
    final fixture = CaptionEnglishFixture()
      ..result = RealClipCaptionResult(
          caption: base.caption,
          captionOptions: const [],
          hooks: const [],
          hashtags: const [],
          seoKeywords: const [],
          searchTitle: '',
          source: base.source,
          platformCaptions: const {
            'TIKTOK':
                CaptionResult(caption: 'Generated TikTok caption', hashtags: [])
          },
          quota: const RealClipCaptionQuota(
              limit: 120, usedThisMonth: 0, remainingThisMonth: 120));
    await _mountCaption(tester, fixture);
    await _type(tester, 'Original shared caption');
    await tapCaptionEnglishControl(tester, 'uploader-platform-captions-toggle');

    final generate = _key('uploader-ai-generate-button');
    await revealCaptionEnglishControl(tester, generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-target-sheet'), findsOneWidget);
    _expectStandardSheet(tester, title: 'Choose channels for AI');
    // Closing returns no targets, so nothing is generated.
    await tester.tap(_key('uploader-ai-target-close'));
    await tester.pumpAndSettle();
    expect(_key('uploader-ai-target-sheet'), findsNothing);
    expect(fixture.requests, isEmpty);

    await tapCaptionEnglishControl(tester, 'ai-caption-target-TIKTOK');
    await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');
    expect(_key('uploader-platform-ai-preview'), findsOneWidget);
    _expectStandardSheet(tester, title: 'AI captions for 1 channel');
    // The header close still answers false: nothing is applied.
    await tester.tap(find.byTooltip('Back to writing'));
    await tester.pumpAndSettle();
    expect(_key('uploader-platform-ai-preview'), findsNothing);
    await revealCaptionEnglishControl(tester, _key('uploader-caption-TIKTOK'));
    expect(_fieldText(tester, 'uploader-caption-TIKTOK'),
        isNot('Generated TikTok caption'));

    // Reopening and applying still returns true and fills the channel.
    await tapCaptionEnglishControl(tester, 'uploader-ai-reopen-result');
    await tester.tap(_key('uploader-platform-ai-apply'));
    await tester.pumpAndSettle();
    await revealCaptionEnglishControl(tester, _key('uploader-caption-TIKTOK'));
    expect(_fieldText(tester, 'uploader-caption-TIKTOK'),
        'Generated TikTok caption');
    expect(fixture.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  for (final (platform, label, account) in const [
    ('TIKTOK', 'TikTok', 'ร้าน TikTok ของฉัน'),
    ('YOUTUBE_SHORTS', 'YouTube Shorts', 'ช่องวิดีโอภาษาไทย'),
  ]) {
    testWidgets(
        '$label channel settings use the shared header with logo and account',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fixture = ChannelsEnglishFixture();
      addTearDown(fixture.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await fixture.mount(tester);
      await tapVideoEnglishControl(tester, 'uploader-select-all-platforms');
      await channelEnglishTap(
          tester, _key('uploader-platform-settings-$platform'));
      expect(_key('uploader-platform-settings-sheet'), findsOneWidget);
      _expectStandardSheet(tester, title: label);
      final header = tester.widget<PostDeeSheetHeader>(find.descendant(
          of: _key('uploader-platform-settings-sheet'),
          matching: find.byType(PostDeeSheetHeader)));
      expect(header.subtitle, account);
      expect(header.leading, isA<SocialPlatformLogo>());
      expect(
          find.descendant(
              of: _key('uploader-platform-settings-sheet'),
              matching: find.text(account)),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('uploader-platform-settings-sheet'),
              matching: find.byTooltip('Close')),
          findsOneWidget);

      // Cancel still returns nothing and keeps the channel selected.
      await channelEnglishTap(tester, _key('uploader-platform-settings-cancel'));
      expect(_key('uploader-platform-settings-sheet'), findsNothing);
      expect(channelEnglishIsSelected(tester, platform), isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
