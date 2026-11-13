import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';

void main() {
  for (final code in ['vi', 'tl']) {
    for (final dark in [false, true]) {
      testWidgets(
          '$code fallback captions stay readable at 320dp 2x (dark=$dark)',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
        addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
        bool? accepted;
        await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: dark ? AppTheme.dark : AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Builder(
              builder: (context) => Scaffold(
                      body: FilledButton(
                    onPressed: () async {
                      accepted = await showPostDeeSheet<bool>(
                          context: context,
                          builder: (_) => const PlatformCaptionPreviewSheet(
                                isFallback: true,
                                charged: false,
                                captions: {
                                  SocialPlatform.tiktok:
                                      'ข้อความลูกค้า · Tiếng Việt 😊',
                                  SocialPlatform.youtubeShorts:
                                      'Original YouTube caption',
                                  SocialPlatform.instagramReels:
                                      'Sariling caption sa Instagram',
                                  SocialPlatform.facebookReels:
                                      'ต้นฉบับ Facebook',
                                },
                              ));
                    },
                    child: const Text('open'),
                  ))),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final caption = find.text('ข้อความลูกค้า · Tiếng Việt 😊');
        await tester.ensureVisible(caption);
        expect(caption, findsOneWidget);
        final apply = find.byKey(const ValueKey('uploader-platform-ai-apply'));
        expect(apply, findsOneWidget);
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(accepted, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
