import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_guide_sheet.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';

import 'support/line_break_expectations.dart';

// Launch audit 2026-12-08, B17: TikTok's permission page may show the name
// of the partner company that connects PostDee, not PostDee, which can look
// like a scam. The TikTok guide says so ahead, without naming the partner.

const _thai =
    'หน้าขออนุญาตของ TikTok อาจแสดงชื่อบริษัทพาร์ตเนอร์ที่เชื่อม PostDee ให้ เป็นเรื่องปกติ';
const _english =
    "TikTok's permission page may show the name of a partner company that connects PostDee. This is expected.";

Finder _note() =>
    find.byKey(const ValueKey('connect-guide-tiktok-partner-note'));

Future<void> _pump(WidgetTester tester, SocialPlatform platform,
    {Locale locale = const Locale('th')}) async {
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!),
    home: Scaffold(
      body: ConnectGuideSheet(platform: platform, returnsAutomatically: true),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the TikTok guide warns about the partner name (Thai)',
      (tester) async {
    await _pump(tester, SocialPlatform.tiktok);
    expect(_note(), findsOneWidget);
    expect(findDisplayText(_thai), findsOneWidget);
  });

  testWidgets('the TikTok guide warns about the partner name (English)',
      (tester) async {
    await _pump(tester, SocialPlatform.tiktok, locale: const Locale('en'));
    expect(findDisplayText(_english), findsOneWidget);
  });

  testWidgets('other platforms do not show it', (tester) async {
    for (final platform in SocialPlatform.values
        .where((platform) => platform != SocialPlatform.tiktok)) {
      await _pump(tester, platform);
      expect(_note(), findsNothing, reason: platform.name);
    }
  });

  test('the note never names the partner', () {
    for (final text in [_thai, _english]) {
      for (final name in ['PostProxy', 'PostPeer']) {
        expect(text.toLowerCase(), isNot(contains(name.toLowerCase())));
      }
    }
  });
}
