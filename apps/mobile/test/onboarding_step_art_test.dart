import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_step_art.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_english_test.dart';

const _liveChannels = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
];

// The flow mounts the story art once above its pages; the standalone
// OnboardingStepArt wraps the same widget frozen at one step.
final _art = find.byType(OnboardingStoryArt);
final _clip = find.byKey(const ValueKey('onboarding-art-clip'));
final _content = find.byKey(const ValueKey('onboarding-art-content'));
final _ground = find.byKey(const ValueKey('onboarding-art-ground'));

/// The fixed slot each logo is laid out in (the drawn logo is centred in it).
final _logoSlots = find.descendant(
    of: _art,
    matching: find.byWidgetPredicate((widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>)
            .value
            .startsWith('onboarding-art-logo-')));

/// Opaque share of each bundled logo PNG's canvas (alpha > 16), measured from
/// the asset files: TikTok 240 of 240, Shorts 482 of 512 tall, Instagram and
/// Facebook Reels 440 of 512.
const _opaqueShare = {
  SocialPlatform.tiktok: 1.0,
  SocialPlatform.youtubeShorts: 482 / 512,
  SocialPlatform.instagramReels: 440 / 512,
  SocialPlatform.facebookReels: 440 / 512,
};

Finder _inArt(Finder matching) => find.descendant(of: _art, matching: matching);

List<SocialPlatform> _artChannels(WidgetTester tester) => tester
    .widgetList<SocialPlatformLogo>(_inArt(find.byType(SocialPlatformLogo)))
    .map((logo) => logo.platform)
    .toList();

bool _paintsDepth(Decoration? decoration) => switch (decoration) {
      BoxDecoration(:final boxShadow, :final gradient) =>
        (boxShadow?.isNotEmpty ?? false) || gradient != null,
      ShapeDecoration(:final shadows, :final gradient) =>
        (shadows?.isNotEmpty ?? false) || gradient != null,
      _ => false,
    };

Widget _artApp({
  required int step,
  required double height,
  required double width,
  String language = 'th',
  bool dark = false,
}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: OnboardingStepArt(step: step, height: height),
        ),
      ),
    ),
  );
}

List<String> _weekdayTexts(WidgetTester tester) => [
      for (var day = 0; day < 7; day++)
        tester
            .widget<Text>(find.byKey(ValueKey('onboarding-art-weekday-$day')))
            .data!,
    ];

/// Every text the art writes (icon glyphs are not text and are skipped).
List<String> _allArtText(WidgetTester tester) => tester
    .widgetList<Text>(_inArt(find.byType(Text)))
    .map((text) => text.data ?? text.textSpan!.toPlainText())
    .toList();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  testWidgets(
      'every step shows exactly the four live channels in the app order',
      (tester) async {
    final fixture = OnboardingEnglishFixture(locale: const Locale('th'));
    await fixture.mount(tester);
    for (var step = 0; step < 3; step++) {
      expect(_art, findsOneWidget, reason: 'step ${step + 1}');
      expect(_artChannels(tester), _liveChannels, reason: 'step ${step + 1}');
      expect(
          _artChannels(tester),
          isNot(anyOf(contains(SocialPlatform.shopeeVideo),
              contains(SocialPlatform.lazadaVideo))));
      if (step < 2) await nextOnboardingEnglish(tester);
    }
    await fixture.close(tester);
  });

  testWidgets('the stock icon tiles are gone from every step', (tester) async {
    final fixture = OnboardingEnglishFixture();
    await fixture.mount(tester);
    for (var step = 0; step < 3; step++) {
      for (final icon in const [
        Icons.hub_outlined,
        Icons.movie_outlined,
        Icons.calendar_month_outlined,
      ]) {
        expect(find.byIcon(icon), findsNothing,
            reason: 'step ${step + 1} still shows $icon');
      }
      if (step < 2) await nextOnboardingEnglish(tester);
    }
    await fixture.close(tester);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'the art paints no shadow, gradient or elevation '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      final fixture = OnboardingEnglishFixture(dark: dark);
      await fixture.mount(tester);
      for (var step = 0; step < 3; step++) {
        final decorations = [
          for (final box
              in tester.widgetList<Container>(_inArt(find.byType(Container))))
            box.decoration,
          for (final box in tester
              .widgetList<DecoratedBox>(_inArt(find.byType(DecoratedBox))))
            box.decoration,
        ];
        expect(decorations, isNotEmpty);
        for (final decoration in decorations) {
          expect(_paintsDepth(decoration), isFalse,
              reason: 'step ${step + 1}: $decoration');
        }
        expect(_inArt(find.byType(PhysicalModel)), findsNothing);
        expect(_inArt(find.byType(PhysicalShape)), findsNothing);
        expect(_inArt(find.byType(Card)), findsNothing);
        for (final material
            in tester.widgetList<Material>(_inArt(find.byType(Material)))) {
          expect(material.elevation, 0, reason: 'step ${step + 1}');
        }
        for (final logo in tester.widgetList<SocialPlatformLogo>(
            _inArt(find.byType(SocialPlatformLogo)))) {
          expect(logo.flat, isTrue);
        }
        if (step < 2) await nextOnboardingEnglish(tester);
      }
      await fixture.close(tester);
    });
  }

  testWidgets('the step 2 clip frame is 9:16 at every art size',
      (tester) async {
    for (final width in [232.0, 300.0]) {
      for (final height in [64.0, 96.0, 128.0, 176.0]) {
        await tester.pumpWidget(_artApp(step: 1, height: height, width: width));
        final size = tester.getSize(_clip);
        expect(size.width / size.height, closeTo(9 / 16, .01),
            reason: '$width x $height: $size');
      }
    }
  });

  testWidgets(
      "step 2 widens step 1's mint home to hold the clip beside the same grid",
      (tester) async {
    final grid = find.byKey(const ValueKey('onboarding-art-channel-grid'));
    final play = find.byKey(const ValueKey('onboarding-art-clip-play'));
    final scrubber = find.byKey(const ValueKey('onboarding-art-clip-scrubber'));
    BoxDecoration ground() =>
        tester.widget<Container>(_ground).decoration! as BoxDecoration;
    for (final width in [272.0, 300.0]) {
      for (final height in [64.0, 96.0, 128.0, 176.0]) {
        final label = '$width x $height';
        await tester.pumpWidget(_artApp(step: 0, height: height, width: width));
        final home = tester.getRect(_ground);
        expect(tester.getRect(_content), home, reason: label);
        final homeGround = ground();
        final homeGrid = tester.getRect(grid);
        final homeSlot = tester.getSize(_logoSlots.first);

        await tester.pumpWidget(_artApp(step: 1, height: height, width: width));
        // No connector lines or any other painted strokes.
        expect(_inArt(find.byType(CustomPaint)), findsNothing, reason: label);
        // One mint ground with step 1's colour, corners, top and bottom.
        final widened = tester.getRect(_ground);
        expect(tester.getRect(_content), widened, reason: label);
        expect(ground().color, homeGround.color, reason: label);
        expect(ground().borderRadius, homeGround.borderRadius, reason: label);
        expect(widened.top, closeTo(home.top, .5), reason: label);
        expect(widened.bottom, closeTo(home.bottom, .5), reason: label);
        expect(widened.width, greaterThan(home.width), reason: label);
        // Step 1's grid and logo size, unchanged.
        final gridRect = tester.getRect(grid);
        expect(gridRect.size.width, closeTo(homeGrid.size.width, .5),
            reason: label);
        expect(gridRect.size.height, closeTo(homeGrid.size.height, .5),
            reason: label);
        expect(gridRect.top, closeTo(homeGrid.top, .5), reason: label);
        for (final slot in _logoSlots.evaluate()) {
          expect(tester.getSize(find.byWidget(slot.widget)), homeSlot,
              reason: label);
        }
        // The clip sits left of the grid, as tall as it, on the same ground.
        final clip = tester.getRect(_clip);
        expect(clip.right, lessThan(gridRect.left), reason: label);
        expect(clip.height, closeTo(gridRect.height, .5), reason: label);
        expect(clip.top, closeTo(gridRect.top, .5), reason: label);
        for (final part in [clip, gridRect]) {
          expect(widened.inflate(.5).contains(part.topLeft), isTrue,
              reason: label);
          expect(widened.inflate(.5).contains(part.bottomRight), isTrue,
              reason: label);
        }
        // The play mark and scrubber are drawn inside the clip.
        for (final mark in [play, scrubber]) {
          expect(find.descendant(of: _clip, matching: mark), findsOneWidget,
              reason: label);
          final rect = tester.getRect(mark);
          expect(clip.inflate(.5).contains(rect.topLeft), isTrue,
              reason: label);
          expect(clip.inflate(.5).contains(rect.bottomRight), isTrue,
              reason: label);
        }
        expect(tester.getRect(scrubber).center.dy, greaterThan(clip.center.dy),
            reason: label);
      }
    }
  });

  testWidgets('step 3 weekday initials follow the locale and show no digits',
      (tester) async {
    await tester.pumpWidget(_artApp(step: 2, height: 176, width: 300));
    final thai = _weekdayTexts(tester);
    final thaiSymbols = MaterialLocalizations.of(tester.element(_art));
    expect(thai, [
      ...thaiSymbols.narrowWeekdays.skip(1),
      thaiSymbols.narrowWeekdays.first,
    ]);
    expect(thai.first, 'จ');

    await tester
        .pumpWidget(_artApp(step: 2, height: 176, width: 300, language: 'en'));
    final english = _weekdayTexts(tester);
    expect(english, ['M', 'T', 'W', 'T', 'F', 'S', 'S']);
    expect(english, isNot(thai));

    for (final language in ['th', 'en']) {
      for (var step = 0; step < 3; step++) {
        await tester.pumpWidget(
            _artApp(step: step, height: 176, width: 300, language: language));
        for (final text in _allArtText(tester)) {
          expect(text, isNot(matches(RegExp(r'[0-9๐-๙]'))),
              reason: '$language step ${step + 1}');
        }
        if (step < 2) expect(_allArtText(tester), isEmpty);
      }
    }
  });

  for (final dark in [false, true]) {
    for (final language in ['th', 'en']) {
      testWidgets(
          'the art lays out cleanly at every slot size '
          '($language, ${dark ? 'dark' : 'light'})', (tester) async {
        for (final width in [232.0, 300.0]) {
          for (final height in [64.0, 96.0, 128.0, 176.0]) {
            for (var step = 0; step < 3; step++) {
              final label = 'step ${step + 1} at $width x $height';
              await tester.pumpWidget(_artApp(
                  step: step,
                  height: height,
                  width: width,
                  language: language,
                  dark: dark));
              expect(tester.takeException(), isNull, reason: label);
              final frame = tester.getRect(_art);
              expect(frame.size, Size(width, height), reason: label);
              final parts = [
                ..._logoSlots.evaluate(),
                ..._clip.evaluate(),
                ..._content.evaluate(),
              ];
              expect(parts, isNotEmpty, reason: label);
              for (final part in parts) {
                final rect = tester.getRect(find.byWidget(part.widget));
                expect(frame.inflate(.5).contains(rect.topLeft), isTrue,
                    reason: '$label: $rect outside $frame');
                expect(frame.inflate(.5).contains(rect.bottomRight), isTrue,
                    reason: '$label: $rect outside $frame');
              }
            }
          }
        }
      });
    }
  }

  testWidgets('the four logos read as one optical size on shared centres',
      (tester) async {
    for (final width in [232.0, 300.0]) {
      for (final height in [64.0, 176.0]) {
        for (var step = 0; step < 3; step++) {
          final label = 'step ${step + 1} at $width x $height';
          await tester
              .pumpWidget(_artApp(step: step, height: height, width: width));
          final slots = <SocialPlatform, Rect>{};
          final visible = <double>[];
          for (final channel in _liveChannels) {
            final slot =
                find.byKey(ValueKey('onboarding-art-logo-${channel.apiValue}'));
            final drawn = find.descendant(
                of: slot, matching: find.byType(SocialPlatformLogo));
            final slotRect = tester.getRect(slot);
            final drawnRect = tester.getRect(drawn);
            slots[channel] = slotRect;
            expect(drawnRect.width / slotRect.width,
                closeTo(opticalLogoScale[channel]!, .001),
                reason: '$label: $channel');
            expect(drawnRect.center.dx, closeTo(slotRect.center.dx, .5),
                reason: '$label: $channel');
            expect(drawnRect.center.dy, closeTo(slotRect.center.dy, .5),
                reason: '$label: $channel');
            visible.add(drawnRect.height * _opaqueShare[channel]!);
          }
          for (final size in visible) {
            expect(size, closeTo(visible.first, .5), reason: label);
          }
          final [tiktok, shorts, instagram, facebook] =
              _liveChannels.map((channel) => slots[channel]!).toList();
          if (step < 2) {
            // Two rows and two columns in reading order.
            expect(shorts.center.dy, closeTo(tiktok.center.dy, .5));
            expect(facebook.center.dy, closeTo(instagram.center.dy, .5));
            expect(instagram.center.dx, closeTo(tiktok.center.dx, .5));
            expect(facebook.center.dx, closeTo(shorts.center.dx, .5));
          } else {
            for (final slot in [shorts, instagram, facebook]) {
              expect(slot.center.dy, closeTo(tiktok.center.dy, .5),
                  reason: label);
            }
          }
        }
      }
    }
  });
  testWidgets('the art adds nothing to the semantics tree', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final channelLabel = RegExp('TikTok|YouTube|Instagram|Facebook|logo',
          caseSensitive: false);
      // Control: a bare logo is announced, so the finder can see it.
      await tester.pumpWidget(const MaterialApp(
          home: SocialPlatformLogo(platform: SocialPlatform.tiktok)));
      expect(find.bySemanticsLabel(channelLabel), findsOneWidget);
      for (final language in ['th', 'en']) {
        for (var step = 0; step < 3; step++) {
          await tester.pumpWidget(
              _artApp(step: step, height: 176, width: 300, language: language));
          final reason = '$language step ${step + 1}';
          expect(find.bySemanticsLabel(channelLabel), findsNothing,
              reason: reason);
          for (final text in _allArtText(tester)) {
            expect(find.bySemanticsLabel(text), findsNothing, reason: reason);
          }
        }
      }
    } finally {
      semantics.dispose();
    }
  });
  testWidgets('SocialPlatformLogo keeps its lifted look by default',
      (tester) async {
    AppTheme.applyThemeMode(ThemeMode.light);
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: SocialPlatformLogo(platform: SocialPlatform.tiktok, size: 40),
      ),
    ));
    final logo = find.byType(SocialPlatformLogo);
    final boxes = tester
        .widgetList<DecoratedBox>(
            find.descendant(of: logo, matching: find.byType(DecoratedBox)))
        .toList();
    expect(boxes, hasLength(1));
    expect(
      boxes.single.decoration,
      BoxDecoration(
        borderRadius: BorderRadius.circular(40 * 0.2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.pitchBlack.withValues(alpha: 0.3),
            blurRadius: 40 * 0.16,
            offset: const Offset(0, 2),
          ),
        ],
      ),
    );
    final clip = tester.widget<ClipRRect>(
        find.descendant(of: logo, matching: find.byType(ClipRRect)));
    expect(clip.borderRadius, BorderRadius.circular(40 * 0.2));
    final image = tester
        .widget<Image>(find.descendant(of: logo, matching: find.byType(Image)));
    expect(image.width, 40);
    expect(image.height, 40);
    expect(image.fit, BoxFit.cover);
    expect(image.image, const AssetImage('assets/images/platforms/tiktok.png'));
    expect(tester.widget<SocialPlatformLogo>(logo).flat, isFalse);

    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: SocialPlatformLogo(
            platform: SocialPlatform.tiktok, size: 40, flat: true),
      ),
    ));
    expect(find.descendant(of: logo, matching: find.byType(DecoratedBox)),
        findsNothing);
    expect(
        tester
            .widget<ClipRRect>(
                find.descendant(of: logo, matching: find.byType(ClipRRect)))
            .borderRadius,
        BorderRadius.circular(40 * 0.2));
  });
}
