import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/video_duration_guide.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;
import 'support/line_break_expectations.dart';

Widget guide(
    {double? duration,
    int? tikTokMax,
    bool direct = false,
    bool english = false,
    String? languageCode,
    bool dark = false,
    bool directPostAvailable = true,
    Map<SocialPlatform, ChannelTrimRange> trimmed = const {},
    ValueChanged<SocialPlatform>? onEditTrim,
    List<SocialPlatform>? visible,
    double textScale = 1}) {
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
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!),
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
          trimmedRanges: trimmed,
          onEditTrim: onEditTrim,
          visiblePlatforms: visible),
    ))),
  );
}

void main() {
  for (final (code, heading, draftMode, directMode) in const [
    ('th', 'ความยาวคลิปที่แต่ละช่องทางรับได้', 'ส่งเป็นร่างใน TikTok', 'โพสต์ตรง'),
    ('en', 'Video length by channel', 'Send as TikTok draft', 'Direct post'),
    ('vi', 'Thời lượng video cho từng kênh', 'Gửi bản nháp TikTok', 'Đăng trực tiếp'),
    (
      'tl',
      'Haba ng video sa bawat channel',
      'Ipadala bilang TikTok draft',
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
    expect(find.text('ยาวเกินไป 110 วินาที'), findsOneWidget);
    expect(find.text('ยาวเกินไป 20 วินาที'), findsOneWidget);
    // TikTok draft transfer, Instagram Reels and Threads (5 min) pass.
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNWidgets(3));
    expect(find.text('ส่งเป็นร่างใน TikTok'), findsOneWidget);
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
      expect(find.text(english ? 'Send as TikTok draft' : 'ส่งเป็นร่างใน TikTok'),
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
    expect(find.text('ยาวเกินไป 20 วินาที'), findsNWidgets(2));
    expect(find.text('รอตรวจบัญชี'), findsNothing);
    // The account, not PostDee's ceiling, sets this limit.
    expect(find.text('PostDee รองรับไม่เกิน 600 วินาที'), findsNothing);
    await tester
        .pumpWidget(guide(duration: 601, tikTokMax: 3600, direct: true));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ตรง'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsOneWidget);
    expect(find.text('PostDee รองรับไม่เกิน 600 วินาที'), findsOneWidget);
    expect(find.text('ยาวเกินไป 1 วินาที'), findsOneWidget);
  });

  testWidgets('unknown Direct Post account never promises the transfer ceiling',
      (tester) async {
    await tester.pumpWidget(guide(duration: 45, direct: true));
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ตรง'), findsOneWidget);
    expect(find.text('รอตรวจบัญชี'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsNothing);
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNWidgets(4));
  });

  testWidgets(
      'draft transfer keeps its own limit when Direct account allows less',
      (tester) async {
    await tester.pumpWidget(guide(duration: 200, tikTokMax: 180));
    await tester.pumpAndSettle();
    expect(find.text('ส่งเป็นร่างใน TikTok'), findsOneWidget);
    expect(find.text('สูงสุด 600 วินาที'), findsOneWidget);
    expect(find.text('โพสต์ตรง: สูงสุด 180 วินาที'), findsOneWidget);
    expect(find.text('ผ่านเกณฑ์เวลา'), findsNWidgets(3));
    expect(find.text('ยาวเกินไป 20 วินาที'), findsOneWidget); // Shorts only.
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
    // The status is text only; the scissors icon beside it was removed as
    // decoration (owner decision 2026-12-01).
    expect(
        tester
            .widget<Text>(statusOf('FACEBOOK_REELS', 'ตัดเหลือ 1:29.5'))
            .style
            ?.color,
        AppTheme.successInk);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('video-duration-FACEBOOK_REELS')),
            matching: find.byIcon(Icons.content_cut_rounded)),
        findsNothing);
    expect(find.textContaining('ยาวเกินไป 162'), findsNothing);
    // Shorts has no part and is still too long.
    expect(statusOf('YOUTUBE_SHORTS', 'ยาวเกินไป 72 วินาที'), findsOneWidget);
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
    expect(statusOf('FACEBOOK_REELS', 'ยาวเกินไป 162 วินาที'), findsOneWidget);
    expect(find.byIcon(Icons.content_cut_rounded), findsNothing);
  });

  group('trim to fit', () {
    final trimToFit = find.byKey(const ValueKey('video-duration-trim-to-fit'));
    final editTrim =
        find.byKey(const ValueKey('video-duration-edit-trim-FACEBOOK_REELS'));

    // "Trim video to fit" moved to the long-clip box above the card
    // (long_clip_actions.dart, owner decision 2026-12-06).
    testWidgets('the card itself never offers trim to fit', (tester) async {
      await tester.pumpWidget(guide(duration: 252, onEditTrim: (_) {}));
      await tester.pumpAndSettle();
      expect(statusOf('FACEBOOK_REELS', 'ยาวเกินไป 162 วินาที'), findsOneWidget);
      expect(trimToFit, findsNothing);
      expect(find.text('ตัดคลิปให้พอดี'), findsNothing);
    });

    testWidgets('a trimmed channel shows the part sent and Edit trim',
        (tester) async {
      final edited = <SocialPlatform>[];
      await tester.pumpWidget(guide(
          duration: 252,
          trimmed: {
            SocialPlatform.facebookReels:
                ChannelTrimRange.snapped(startSeconds: 20.5, endSeconds: 110),
          },
          onEditTrim: edited.add));
      await tester.pumpAndSettle();
      expect(statusOf('FACEBOOK_REELS', 'ตัดเหลือ 1:29.5'), findsOneWidget);
      final part = find.byKey(const ValueKey('video-duration-part-FACEBOOK_REELS'));
      expect(
          tester
              .widget<Text>(part)
              .data!
              .replaceAll('\u2060', '')
              .replaceAll('\u00a0', ' '),
          'ส่งช่วง 0:20.5–1:50.0');
      final edit =
          find.byKey(const ValueKey('video-duration-edit-trim-FACEBOOK_REELS'));
      expect(find.descendant(of: edit, matching: find.text('แก้ช่วง')),
          findsOneWidget);
      // Only the trimmed channel has the action.
      expect(
          find.byKey(const ValueKey('video-duration-edit-trim-YOUTUBE_SHORTS')),
          findsNothing);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(edited, [SocialPlatform.facebookReels]);
    });

    testWidgets('without an edit callback a trimmed channel has no action',
        (tester) async {
      await tester.pumpWidget(guide(duration: 252, trimmed: trimmed));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('video-duration-part-FACEBOOK_REELS')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('video-duration-edit-trim-FACEBOOK_REELS')),
          findsNothing);
    });

    for (final (code, part, edit) in const [
      ('en', 'Sends 0:00.0–1:29.5', 'Edit trim'),
      ('vi', 'Gửi đoạn 0:00.0–1:29.5', 'Sửa đoạn cắt'),
      ('tl', 'Ipapadala ang 0:00.0–1:29.5', 'I-edit ang trim'),
    ]) {
      testWidgets('$code trim actions are localized', (tester) async {
        await tester.pumpWidget(guide(
            duration: 252,
            trimmed: trimmed,
            languageCode: code,
            onEditTrim: (_) {}));
        await tester.pumpAndSettle();
        expect(find.text(part), findsOneWidget);
        expect(find.text(edit), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final dark in [false, true]) {
      for (final scale in [1.3, 2.0]) {
        testWidgets('fits 360 dp at ${scale}x text (dark: $dark)',
            (tester) async {
          tester.view.physicalSize = const Size(360, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(guide(
              duration: 252,
              dark: dark,
              textScale: scale,
              trimmed: trimmed,
              onEditTrim: (_) {}));
          await tester.pumpAndSettle();
          expect(editTrim, findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('connected channels only', () {
    Finder row(SocialPlatform platform) =>
        find.byKey(ValueKey('video-duration-${platform.apiValue}'));
    final tikTokNote = find.byKey(const ValueKey('video-duration-note-tiktok'));
    final shortsNote = find.byKey(const ValueKey('video-duration-note-shorts'));

    List<SocialPlatform> listedRows(WidgetTester tester) {
      final rows = [
        for (final platform in VideoDurationGuide.platforms)
          if (row(platform).evaluate().isNotEmpty) platform,
      ]..sort((a, b) =>
          tester.getTopLeft(row(a)).dy.compareTo(tester.getTopLeft(row(b)).dy));
      return rows;
    }

    testWidgets('rows keep the card order, not the order given',
        (tester) async {
      await tester.pumpWidget(guide(duration: 200, visible: const [
        SocialPlatform.youtubeShorts,
        SocialPlatform.threads,
        SocialPlatform.tiktok,
      ]));
      await tester.pumpAndSettle();
      expect(listedRows(tester), [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.threads,
      ]);
      expect(find.text('Facebook Reels'), findsNothing);
      expect(find.text('Instagram Reels'), findsNothing);
      // Dividers only between the listed rows, plus the one over the notes.
      expect(find.byType(Divider), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    for (final (label, visible) in const [
      ('null', null),
      ('empty', <SocialPlatform>[]),
      ('no listed channel', [SocialPlatform.shopeeVideo]),
    ]) {
      testWidgets('$label lists all five channels', (tester) async {
        await tester.pumpWidget(guide(duration: 200, visible: visible));
        await tester.pumpAndSettle();
        expect(listedRows(tester), VideoDurationGuide.platforms);
        expect(tikTokNote, findsOneWidget);
        expect(shortsNote, findsOneWidget);
      });
    }

    testWidgets('each note shows only with its own channel', (tester) async {
      await tester.pumpWidget(
          guide(duration: 200, visible: const [SocialPlatform.tiktok]));
      await tester.pumpAndSettle();
      expect(tikTokNote, findsOneWidget);
      expect(shortsNote, findsNothing);
      expect(
          find.text('ร่างใน TikTok ต้องไปโพสต์ต่อในแอป TikTok'),
          findsOneWidget);

      await tester.pumpWidget(
          guide(duration: 200, visible: const [SocialPlatform.youtubeShorts]));
      await tester.pumpAndSettle();
      expect(tikTokNote, findsNothing);
      expect(shortsNote, findsOneWidget);
      expect(find.text('คลิปแนวนอนจะเติมแถบดำให้เป็น Shorts อัตโนมัติ'),
          findsOneWidget);
    });

    // The owner, 2026-12-06: a Direct Post goes live on TikTok by itself, so
    // telling the seller to finish a draft in the TikTok app is wrong there.
    for (final english in [false, true]) {
      testWidgets(
          '${english ? 'English' : 'Thai'} TikTok note shows only for a draft',
          (tester) async {
        final draftNote = english
            ? 'Finish TikTok drafts in the TikTok app.'
            : 'ร่างใน TikTok ต้องไปโพสต์ต่อในแอป TikTok';
        await tester.pumpWidget(guide(duration: 200, english: english));
        await tester.pumpAndSettle();
        expect(tikTokNote, findsOneWidget);
        expect(find.text(draftNote), findsOneWidget);

        await tester.pumpWidget(
            guide(duration: 200, english: english, direct: true));
        await tester.pumpAndSettle();
        expect(tikTokNote, findsNothing);
        expect(find.text(draftNote), findsNothing);
        // The Shorts note does not depend on the TikTok send mode.
        expect(shortsNote, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Direct Post with TikTok alone leaves no footnote divider',
        (tester) async {
      await tester.pumpWidget(guide(
          duration: 200, direct: true, visible: const [SocialPlatform.tiktok]));
      await tester.pumpAndSettle();
      expect(tikTokNote, findsNothing);
      expect(shortsNote, findsNothing);
      expect(find.byType(Divider), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('without TikTok or Shorts there is no divider or footnote',
        (tester) async {
      await tester.pumpWidget(guide(duration: 200, visible: const [
        SocialPlatform.facebookReels,
        SocialPlatform.instagramReels,
      ]));
      await tester.pumpAndSettle();
      expect(tikTokNote, findsNothing);
      expect(shortsNote, findsNothing);
      // The one divider sits between the two rows.
      expect(find.byType(Divider), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('both notes are separate lines, TikTok first', (tester) async {
      await tester.pumpWidget(guide(duration: 200, english: true));
      await tester.pumpAndSettle();
      expect(
          find.text('Finish TikTok drafts in the TikTok app.'),
          findsOneWidget);
      expect(
          find.text('Landscape clips get black bars to post as Shorts.'),
          findsOneWidget);
      expect(tester.getTopLeft(shortsNote).dy,
          greaterThan(tester.getBottomLeft(tikTokNote).dy));
      // The notes come after the last row.
      expect(
          tester.getTopLeft(tikTokNote).dy,
          greaterThan(
              tester.getBottomLeft(row(SocialPlatform.threads)).dy));
    });

    for (final english in [false, true]) {
      for (final scale in [1.3, 2.0]) {
        testWidgets(
            '${english ? 'English' : 'Thai'} filtered card fits 360 dp at '
            '${scale}x text', (tester) async {
          tester.view.physicalSize = const Size(360, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(guide(
              duration: 252,
              english: english,
              textScale: scale,
              visible: const [
                SocialPlatform.tiktok,
                SocialPlatform.youtubeShorts
              ]));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  // The owner, 2026-12-06: the footnote ended "...ความยาวขึ้นกับ / บัญชี" with
  // one word alone. It is now one short sentence per line, and no line may
  // leave a word alone at phone widths in any interface language.
  group('footnote', () {
    const notes = {
      'th': (
        'ร่างใน TikTok ต้องไปโพสต์ต่อในแอป TikTok',
        'คลิปแนวนอนจะเติมแถบดำให้เป็น Shorts อัตโนมัติ'
      ),
      'en': (
        'Finish TikTok drafts in the TikTok app.',
        'Landscape clips get black bars to post as Shorts.'
      ),
      'vi': (
        'Hoàn tất bản nháp TikTok trong ứng dụng TikTok.',
        'Video ngang được thêm viền đen thành Shorts.'
      ),
      'tl': (
        'Tapusin ang mga TikTok draft sa TikTok app.',
        'May itim na bar ang landscape na video sa Shorts.'
      ),
      'ja': (
        'TikTokの下書きはTikTokアプリで仕上げてください。',
        '横向きのクリップには黒帯が付き、Shortsとして投稿されます。'
      ),
      'es': (
        'Termina tus borradores en la app de TikTok.',
        'Clips horizontales con barras negras en Shorts.'
      ),
      'pt': (
        'Finalize seus rascunhos no app do TikTok.',
        'Clipes horizontais têm barras pretas no Shorts.'
      ),
    };
    for (final MapEntry(key: code, value: (tikTok, shorts)) in notes.entries) {
      for (final width in [360.0, 393.0]) {
        for (final scale in [1.0, 1.3]) {
          testWidgets('$code keeps no word alone at $width dp, ${scale}x text',
              (tester) async {
            await tester.runAsync(loadOnboardingEnglishFonts);
            tester.view.physicalSize = Size(width, 2400);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            await tester.pumpWidget(guide(
                duration: 240, languageCode: code, textScale: scale));
            await tester.pumpAndSettle();
            final column = tester
                .getSize(find.byKey(const ValueKey('video-duration-guide')))
                .width;
            for (final note in [tikTok, shorts]) {
              final text = findDisplayText(note);
              expect(text, findsOneWidget, reason: note);
              expectNoShortLastLine(tester, text,
                  // The card's own padding is inside its width.
                  width: column - 2 * AppTheme.spaceLg);
            }
            expect(find.textContaining('ความยาวขึ้นกับบัญชี'), findsNothing);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
