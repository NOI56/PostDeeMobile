import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_kinds.dart';

import 'uploader_wizard_test_navigation.dart';

Finder captionControl(String key) => find.byKey(ValueKey(key));

Future<void> settleCaptionUi(WidgetTester tester) async {
  if (captionControl('uploader-ai-waiting-indicator').evaluate().isNotEmpty) {
    await tester.pump(const Duration(milliseconds: 300));
  } else {
    await tester.pumpAndSettle();
  }
}

Future<void> closeCaptionSheet(WidgetTester tester) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.binding.handlePopRoute();
  await settleCaptionUi(tester);
}

Future<void> openCaptionSettings(WidgetTester tester) async {
  if (captionControl('uploader-ai-settings-sheet').evaluate().isNotEmpty) {
    return;
  }
  if (captionControl('uploader-ai-target-sheet').evaluate().isNotEmpty) {
    await closeCaptionSheet(tester);
  }
  final gear = captionControl('uploader-ai-settings-button');
  tester.state<ScrollableState>(uploaderMainScroll).position.jumpTo(0);
  await tester.pump();
  await tester.scrollUntilVisible(gear, 160, scrollable: uploaderMainScroll);
  await tester.ensureVisible(gear);
  await settleCaptionUi(tester);
  await tester.tap(gear);
  await settleCaptionUi(tester);
  expect(captionControl('uploader-ai-settings-sheet'), findsOneWidget);
}

Future<void> selectCaptionPlatform(
    WidgetTester tester, SocialPlatform platform) async {
  final picker = captionControl('uploader-caption-platform');
  expect(picker, findsOneWidget);
  if (tester.state<FormFieldState<SocialPlatform>>(picker).value == platform) {
    return;
  }
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await settleCaptionUi(tester);
  await tester.ensureVisible(picker);
  await settleCaptionUi(tester);
  await tester.tap(picker);
  await settleCaptionUi(tester);
  // A reminder kind is listed by its localized kind name.
  final labels = {
    platform.label,
    for (final language in const ['th', 'en'])
      platform.localizedLabel(language),
  };
  final choice = find
      .byWidgetPredicate((widget) => widget is Text && labels.contains(widget.data))
      .last;
  await tester.ensureVisible(choice);
  await tester.tap(choice);
  await settleCaptionUi(tester);
  expect(tester.state<FormFieldState<SocialPlatform>>(picker).value, platform);
}

/// Follow the visible UI to controls moved into settings or target selection.
Future<void> revealCaptionControl(WidgetTester tester, Finder finder) async {
  final description = finder.describeMatch(Plurality.one);
  final category = RegExp(
          r'uploader-caption-(TIKTOK|YOUTUBE_SHORTS|INSTAGRAM_REELS|'
          r'INSTAGRAM_PERSONAL|FACEBOOK_REELS|FACEBOOK_PROFILE|FACEBOOK_GROUP)')
      .firstMatch(description)
      ?.group(1);
  if (category != null &&
      captionControl('uploader-caption-$category').evaluate().isEmpty &&
      captionControl('uploader-caption-platform').evaluate().isNotEmpty) {
    for (final key in [
      'uploader-ai-target-sheet',
      'uploader-ai-settings-sheet'
    ]) {
      if (captionControl(key).evaluate().isNotEmpty) {
        await closeCaptionSheet(tester);
      }
    }
    await selectCaptionPlatform(
        tester,
        SocialPlatform.values
            .singleWhere((value) => value.apiValue == category));
  }
  final inSettings = [
    'uploader-caption-language',
    'uploader-ai-caption-tier',
    'uploader-ai-style-summary',
    'uploader-ai-style-button',
    'uploader-ai-guidance-field',
    'uploader-ai-guidance-input',
  ].any(description.contains);
  if (inSettings && finder.evaluate().isEmpty) {
    await openCaptionSettings(tester);
  }
  if (description.contains('ai-caption-target-') && finder.evaluate().isEmpty) {
    final generate = captionControl('uploader-ai-generate-button');
    await revealCaptionControl(tester, generate);
    await tester.tap(generate);
    await settleCaptionUi(tester);
    expect(captionControl('uploader-ai-target-sheet'), findsOneWidget);
  }
  final styleSheet = captionControl('uploader-ai-style-sheet');
  final insideStyle = styleSheet.evaluate().isNotEmpty &&
      find.descendant(of: styleSheet, matching: finder).evaluate().isNotEmpty;
  for (final sheetKey in [
    'uploader-ai-target-sheet',
    'uploader-ai-settings-sheet'
  ]) {
    final sheet = captionControl(sheetKey);
    if (sheet.evaluate().isNotEmpty &&
        finder.evaluate().isNotEmpty &&
        find.descendant(of: sheet, matching: finder).evaluate().isEmpty &&
        !insideStyle &&
        !inSettings &&
        !description.contains('ai-caption-target-')) {
      await closeCaptionSheet(tester);
    }
  }
  if (finder.evaluate().isEmpty) {
    final sheet = find.byWidgetPredicate((widget) =>
        widget.key == const ValueKey('uploader-ai-settings-sheet') ||
        widget.key == const ValueKey('uploader-ai-target-sheet'));
    final scroll = sheet.evaluate().isEmpty
        ? uploaderMainScroll
        : find.descendant(of: sheet, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(finder, 160, scrollable: scroll);
  }
  await tester.ensureVisible(finder);
  await settleCaptionUi(tester);
}

Future<void> confirmCaptionTargets(WidgetTester tester) async {
  final confirm = captionControl('uploader-ai-target-confirm');
  await tester.ensureVisible(confirm);
  await tester.tap(confirm);
  await settleCaptionUi(tester);
}

Future<void> generateCaption(WidgetTester tester, {bool settle = true}) async {
  if (captionControl('uploader-ai-target-sheet').evaluate().isEmpty) {
    final action = captionControl('uploader-ai-generate-button');
    await revealCaptionControl(tester, action);
    await tester.tap(action);
    // Mount a newly started waiting indicator before deciding whether this is
    // a finite modal transition or a deliberately pending AI request.
    await tester.pump();
    await settleCaptionUi(tester);
  }
  if (captionControl('uploader-ai-target-sheet').evaluate().isNotEmpty) {
    final confirm = captionControl('uploader-ai-target-confirm');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
  }
  if (settle) {
    await settleCaptionUi(tester);
  } else {
    await tester.pump();
  }
}
