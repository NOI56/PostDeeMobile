import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/video_duration_guide.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

Widget guide(
    {double? duration,
    int? tikTokMax,
    bool direct = false,
    bool english = false,
    String? languageCode,
    bool dark = false,
    bool directPostAvailable = true,
    Map<SocialPlatform, ChannelTrimRange> trimmed = const {}}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: Locale(languageCode ?? (english ? 'en' : 'th')),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    home: Scaffold(
        body: SingleChildScrollView(
            child: Padding(
      padding: AppTheme.screenPadding,
      child: VideoDurationGuide(
          durationSeconds: duration,
          tikTokMaxDurationSeconds: tikTokMax,
          tikTokPublishMode: direct
              ? TikTokPublishMode.directPost
              : TikTokPublishMode.inboxDraft,
          tikTokDirectPostAvailable: directPostAvailable,
          trimmedRanges: trimmed),
    ))),
  );
}

void main() {
  for (final (code, heading, draftMode, directMode) in const [
    ('th', 'ความยาวคลิปที่แต่ละช่องทางรับได้', 'ส่งเป็นร่าง', 'โพสต์ตรง'),
    ('en', 'Video length by channel', 'Send as draft', 'Direct post'),
    ('vi', 'Thời lượng video cho từng kênh', 'Gửi bản nháp', 'Đăng trực tiếp'),
    (
      'tl',
      'Haba ng video sa bawat channel',
      'Ipadala bilang draft',
      'Direktang post'
    ),
  ]) {
    testWidgets('$code video duration heading is fully localized',
        (tester) async {
      await tester.pumpWidget(guide(languageCode: code));
      await tester.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
      expect(find.text('Video length by kênh'), findsNothing);
      for (final platform in [
        'TikTok',
        'Facebook Reels',
        'Instagram Reels',
        'YouTube Shorts'
      ]) {
        expect(find.text(platform), findsOneWidget);
      }
      expect(find.text(draftMode), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$code TikTok send mode label follows the selected mode',
        (tester) async {
      await tester.pumpWidget(guide(languageCode: code, direct: true));
      await tester.pumpAndSettle();
      expect(find.text(directMode), findsOneWidget);
      expect(find.text(draftMode), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'show seconds before selecting a clip without claiming compatibility',
      (tester) async {
    await tester.pumpWidget(guide());
    await tester.pumpAndSettle();
    expect(find.textContaining('600'), findsOneWidget);
    expect(find.textContaining('3–90 '), findsOneWidget);
    expect(find.textContaining('3–900 '), findsOneWidget);
    expect(find.textContaining('180'), findsOneWidget);
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a 200 second clip exceeds Facebook and Shorts but TikTok stays unknown',
      (tester) async {
    await tester.pumpWidget(guide(duration: 200));
    await tester.pumpAndSettle();
    expect(find.text('ยาวเกิน 110 วินาที'), findsOneWidget);
    expect(find.text('ยาวเกิน 20 วินาที'), findsOneWidget);
    // TikTok draft transfer and Instagram Reels both pass.
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNWidgets(2));
    expect(find.text('ส่งเป็นร่าง'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsOneWidget);
    // An unchecked Direct Post account adds nothing to a draft row.
    expect(find.textContaining('โพสต์ตรง'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final english in [false, true]) {
    testWidgets(
        '${english ? 'English' : 'Thai'} closed Direct Post shows only the draft limit',
        (tester) async {
      await tester.pumpWidget(
          guide(duration: 200, english: english, directPostAvailable: false));
      await tester.pumpAndSettle();
      expect(find.text(english ? 'Send as draft' : 'ส่งเป็นร่าง'),
          findsOneWidget);
      expect(find.text(english ? 'Up to 600 seconds' : 'สูงสุด 600 วินาที'),
          findsOneWidget);
      expect(find.textContaining(english ? 'Direct post' : 'โพสต์ตรง'),
          findsNothing);
      expect(find.byKey(const ValueKey('video-duration-tiktok-retry')),
          findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'TikTok uses actual creator limit and respects the integration ceiling',
      (tester) async {
    await tester.pumpWidget(guide(duration: 200, tikTokMax: 180, direct: true));
    await tester.pumpAndSettle();
    expect(find.text('ยาวเกิน 20 วินาที'), findsNWidgets(2));
    expect(find.text('รอตรวจบัญชี'), findsNothing);
    // The account, not PostDee's ceiling, sets this limit.
    expect(find.text('PostDee รองรับไม่เกิน 600 วินาที'), findsNothing);
    await tester
        .pumpWidget(guide(duration: 601, tikTokMax: 3600, direct: true));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ตรง'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsOneWidget);
    expect(find.text('PostDee รองรับไม่เกิน 600 วินาที'), findsOneWidget);
    expect(find.text('ยาวเกิน 1 วินาที'), findsOneWidget);
  });

  testWidgets('unknown Direct Post account never promises the transfer ceiling',
      (tester) async {
    await tester.pumpWidget(guide(duration: 45, direct: true));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ตรง'), findsOneWidget);
    expect(find.text('รอตรวจบัญชี'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsNothing);
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNWidgets(3));
  });

  testWidgets(
      'draft transfer keeps its own limit when Direct account allows less',
      (tester) async {
    await tester.pumpWidget(guide(duration: 200, tikTokMax: 180));
    await tester.pumpAndSettle();
    expect(find.text('ส่งเป็นร่าง'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsOneWidget);
    expect(find.text('โพสต์ตรง: สูงสุด 180 วินาที'), findsOneWidget);
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNWidgets(2));
    expect(find.text('ยาวเกิน 20 วินาที'), findsOneWidget); // Shorts only.
  });

  for (final tikTokMax in [600, 3600]) {
    testWidgets(
        'a draft row is as short as the other rows when the Direct limit '
        'is no lower ($tikTokMax s)', (tester) async {
      await tester.pumpWidget(guide(duration: 8, tikTokMax: tikTokMax));
      await tester.pumpAndSettle();
      final tikTok = find.byKey(const ValueKey('video-duration-TIKTOK'));
      expect(
          find.descendant(of: tikTok, matching: find.textContaining('โพสต์ตรง')),
          findsNothing);
      expect(find.descendant(of: tikTok, matching: find.text('ผ่านเกณฑ์เวลา')),
          findsOneWidget);
      expect(
          tester.getSize(tikTok).height,
          tester
              .getSize(
                  find.byKey(const ValueKey('video-duration-FACEBOOK_REELS')))
              .height);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failed Direct limit check keeps its line beside the retry',
      (tester) async {
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      theme: AppTheme.light,
      home: Scaffold(
          body: SingleChildScrollView(
              child: VideoDurationGuide(
                  durationSeconds: 8,
                  tikTokConnected: true,
                  tikTokLimitFailed: true,
                  onRetryTikTokLimit: () {}))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ตรง: รอตรวจบัญชี'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-duration-tiktok-retry')),
        findsOneWidget);
  });

  testWidgets('both Reel destinations show the exact minimum', (tester) async {
    await tester.pumpWidget(guide(duration: 2.9));
    await tester.pumpAndSettle();
    expect(find.text('ต้องยาวอย่างน้อย 3 วินาที'), findsNWidgets(2));
  });

  testWidgets('small phone and English dark variant have no layout errors',
      (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(guide(duration: 200, english: true, dark: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('200'), findsOneWidget);
    expect(find.textContaining('180'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  final trimmed = {
    SocialPlatform.facebookReels:
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5),
  };

  Finder statusOf(String platform, String text) => find.descendant(
      of: find.byKey(ValueKey('video-duration-$platform')),
      matching: find.text(text));

  testWidgets('a trimmed channel shows its part length instead of too long',
      (tester) async {
    await tester.pumpWidget(guide(duration: 252, trimmed: trimmed));
    await tester.pumpAndSettle();
    expect(statusOf('FACEBOOK_REELS', 'ตัดเหลือ 1:29.5'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('video-duration-FACEBOOK_REELS')),
            matching: find.byIcon(Icons.content_cut_rounded)),
        findsOneWidget);
    expect(find.textContaining('ยาวเกิน 162'), findsNothing);
    // Shorts has no part and is still too long.
    expect(statusOf('YOUTUBE_SHORTS', 'ยาวเกิน 72 วินาที'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (code, text) in const [
    ('en', 'Trimmed to 1:29.5'),
    ('vi', 'Đã cắt còn 1:29.5'),
    ('tl', 'Na-trim sa 1:29.5'),
  ]) {
    testWidgets('$code trimmed channel status is localized', (tester) async {
      await tester.pumpWidget(
          guide(duration: 252, trimmed: trimmed, languageCode: code));
      await tester.pumpAndSettle();
      expect(statusOf('FACEBOOK_REELS', text), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without trimmed ranges the guide is unchanged', (tester) async {
    await tester.pumpWidget(guide(duration: 252));
    await tester.pumpAndSettle();
    expect(statusOf('FACEBOOK_REELS', 'ยาวเกิน 162 วินาที'), findsOneWidget);
    expect(find.byIcon(Icons.content_cut_rounded), findsNothing);
  });
}
