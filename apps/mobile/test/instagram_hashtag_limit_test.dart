import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/instagram_hashtag_limit.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';

import 'support/line_break_expectations.dart';

Widget _app(Widget child,
    {String language = 'th', bool dark = false, double scale = 1}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: child!),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

const _sixTags = 'ของดีราคาถูก #ขายดี #ของแท้ #ส่งไว #ลดราคา #รีวิว #ร้านค้า';
const _fiveTags = 'ของดีราคาถูก #ขายดี #ของแท้ #ส่งไว #ลดราคา #รีวิว';

/// The warning's line of text, wherever it shows.
Finder _warningLine() => find.descendant(
    of: find.byType(InstagramHashtagWarning), matching: find.byType(Text));

void main() {
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('countCaptionHashtags', () {
    test('counts Thai, English and repeated tags the seller can see', () {
      expect(countCaptionHashtags(''), 0);
      expect(countCaptionHashtags('ไม่มีแท็ก'), 0);
      expect(countCaptionHashtags(_fiveTags), 5);
      expect(countCaptionHashtags(_sixTags), 6);
      expect(countCaptionHashtags('#sale #Sale #sale'), 3);
      // Thai vowels and tone marks are combining marks inside one tag.
      expect(countCaptionHashtags('#น้ำพริกแม่ศรี'), 1);
      expect(countCaptionHashtags('#ร้านค้า🔥#ของแท้'), 2);
      expect(countCaptionHashtags('ขึ้นบรรทัด\n#one\n#two,#three.'), 3);
    });

    test('counts tags written without spaces', () {
      expect(countCaptionHashtags('#ขายดี#ของแท้#ส่งไว'), 3);
      expect(countCaptionHashtags('#a#b#c#d#e#f'), 6);
    });

    test('ignores links, entities, digits-only tags and bare signs', () {
      expect(countCaptionHashtags('https://example.com/page#part'), 0);
      expect(countCaptionHashtags('ร้าน&#35;ดี'), 0);
      expect(countCaptionHashtags('อันดับ #1 ของร้าน #2024'), 0);
      expect(countCaptionHashtags('# ไม่ใช่แท็ก ##'), 0);
      expect(countCaptionHashtags('#ปี2024 #2024ใหม่'), 2);
    });
  });

  group('instagram hashtag warning', () {
    final copy = {
      'th': 'Instagram ใส่แฮชแท็กได้ไม่เกิน 5 อันต่อโพสต์ '
          'แคปชั่นนี้มี 6 อัน ควรลบให้เหลือ 5 อัน',
      'en': 'Instagram allows up to 5 hashtags per post. '
          'This caption has 6. Keep 5 or fewer.',
      'vi': 'Instagram cho phép tối đa 5 hashtag mỗi bài đăng. '
          'Chú thích này có 6 hashtag. Hãy giữ tối đa 5.',
      'tl': 'Hanggang 5 hashtag lang ang pinapayagan ng Instagram sa bawat '
          'post. May 6 hashtag ang caption na ito. Panatilihin sa 5 o mas '
          'kaunti.',
    };

    for (final entry in copy.entries) {
      testWidgets('names the count in ${entry.key}', (tester) async {
        late String? warning;
        late String? none;
        await tester.pumpWidget(_app(
            Builder(builder: (context) {
              warning = instagramHashtagWarningText(context, _sixTags);
              none = instagramHashtagWarningText(context, _fiveTags);
              return const SizedBox();
            }),
            language: entry.key));
        expect(warning, entry.value);
        expect(none, isNull);
      });
    }

    testWidgets('shows a quiet line only above five hashtags', (tester) async {
      await tester.pumpWidget(_app(const Column(children: [
        InstagramHashtagWarning(
            key: ValueKey('five'), caption: _fiveTags),
        InstagramHashtagWarning(key: ValueKey('six'), caption: _sixTags),
      ])));
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('five')),
              matching: find.byType(Text)),
          findsNothing);
      // Text only: an amber line, no icon (owner decision 2026-12-01).
      final six = find.descendant(
          of: find.byKey(const ValueKey('six')), matching: find.byType(Text));
      expect(six, findsOneWidget);
      expect(tester.widget<Text>(six).style?.color, AppTheme.warning);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('six')),
              matching: find.byType(Icon)),
          findsNothing);
      expect(
          findDisplayText('Instagram ใส่แฮชแท็กได้ไม่เกิน 5 อันต่อโพสต์ '
              'แคปชั่นนี้มี 6 อัน ควรลบให้เหลือ 5 อัน'),
          findsOneWidget);
    });

    for (final language in ['th', 'en', 'vi', 'tl']) {
      for (final dark in [false, true]) {
        testWidgets(
            'fits a 360 dp phone at 2x text in $language dark=$dark',
            (tester) async {
          tester.view.physicalSize = const Size(360, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(_app(
              const InstagramHashtagWarning(caption: _sixTags),
              language: language,
              dark: dark,
              scale: 2));
          expect(tester.takeException(), isNull);
          expect(_warningLine(), findsOneWidget);
        });
      }
    }
  });

  group('per-channel caption fields', () {
    Widget fields(Map<SocialPlatform, String> captions) => _app(
        PlatformCaptionFields(
            captions: captions,
            onChanged: (_, __) {},
            validationMessage: (_) => null),
        language: 'en');

    testWidgets('only the Instagram card warns, and posting is not blocked',
        (tester) async {
      await tester.pumpWidget(fields({
        SocialPlatform.tiktok: _sixTags,
        SocialPlatform.youtubeShorts: _sixTags,
        SocialPlatform.instagramReels: _sixTags,
        SocialPlatform.facebookReels: _sixTags,
      }));
      final warning =
          find.byKey(const ValueKey('uploader-caption-instagram-hashtag-warning'));
      expect(warning, findsOneWidget);
      expect(
          find.descendant(
              of: warning,
              matching: findDisplayText(
                  'Instagram allows up to 5 hashtags per post. '
                      'This caption has 6. Keep 5 or fewer.')),
          findsOneWidget);
      expect(_warningLine(), findsOneWidget,
          reason: 'TikTok, YouTube and Facebook keep their own rules');
      // A warning is not a field error: the field stays valid.
      final instagram = tester.widget<TextField>(find.byKey(ValueKey(
          'uploader-caption-${SocialPlatform.instagramReels.apiValue}')));
      expect(instagram.decoration!.errorText, isNull);
      expect(instagram.decoration!.error, isNull);
    });

    testWidgets('the warning leaves once the caption has five hashtags',
        (tester) async {
      await tester.pumpWidget(fields({SocialPlatform.instagramReels: _sixTags}));
      expect(_warningLine(), findsOneWidget);
      await tester.pumpWidget(fields({SocialPlatform.instagramReels: _fiveTags}));
      await tester.pump();
      expect(_warningLine(), findsNothing);
    });
  });
}
