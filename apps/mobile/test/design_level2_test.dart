import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/cover_video_timeline.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_theme_picker.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_flow.dart';
import 'package:postdee_mobile/features/onboarding/onboarding_step_art.dart';
import 'package:postdee_mobile/features/profile/edit_profile_screen.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';

/// Screen-level design rules from the second design audit: flat surfaces,
/// no decorative glow, and controls that stay legible.
Widget _app(Widget home, {Locale locale = const Locale('th')}) => MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

bool _hasGlow(Decoration? decoration) =>
    (decoration is BoxDecoration &&
        ((decoration.boxShadow?.isNotEmpty ?? false) ||
            decoration.gradient != null)) ||
    (decoration is ShapeDecoration &&
        ((decoration.shadows?.isNotEmpty ?? false) ||
            decoration.gradient != null));

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  testWidgets('edit profile uses the flat round avatar and screen background',
      (tester) async {
    await tester.pumpWidget(_app(const EditProfileScreen(
      initialDraft: ProfileDraft(
        displayName: 'Mina',
        storeName: '',
        accountEmail: 'owner@example.com',
        accountUserId: 'owner',
      ),
      email: 'owner@example.com',
      emailVerified: true,
    )));
    await tester.pumpAndSettle();

    final avatar = tester.widget<Container>(
        find.byKey(const ValueKey('edit-profile-avatar-initial')));
    final decoration = avatar.decoration! as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(_hasGlow(decoration), isFalse);

    // A transparent scaffold leaves a white strip behind the app bar; the
    // theme's screen color keeps it in line with other pushed screens.
    final scaffold = tester.widget<Scaffold>(find.descendant(
        of: find.byType(EditProfileScreen), matching: find.byType(Scaffold)));
    expect(scaffold.backgroundColor, isNull);
  });

  testWidgets('locked theme categories keep their lock icon when selected',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: SingleChildScrollView(
        child: BioThemePicker(
          hasPremiumThemeAccess: false,
          appearance: const LinkInBioAppearance(),
          onChanged: (_) {},
        ),
      ),
    )));
    await tester.pumpAndSettle();

    for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) {
      expect(chip.showCheckmark, isFalse,
          reason: 'The selected fill already marks the choice; a checkmark '
              'would cover the lock icon.');
    }
  });

  testWidgets('onboarding illustration has no decorative glow',
      (tester) async {
    await tester.pumpWidget(_app(OnboardingFlow(onFinished: () {})));
    await tester.pumpAndSettle();

    for (var step = 0; step < 3; step++) {
      final glowing = find.byWidgetPredicate(
          (widget) => widget is Container && _hasGlow(widget.decoration));
      expect(glowing, findsNothing);
      // The page itself sits on the shared gradient background, so check
      // DecoratedBox (and Container) inside the illustration only.
      final art = find.byType(OnboardingStoryArt);
      expect(art, findsOneWidget);
      final glowingArt = find.descendant(
          of: art,
          matching: find.byWidgetPredicate((widget) =>
              (widget is DecoratedBox && _hasGlow(widget.decoration)) ||
              (widget is Container && _hasGlow(widget.decoration))));
      expect(glowingArt, findsNothing, reason: 'step ${step + 1}');
      if (step < 2) {
        await tester.tap(find.byKey(const ValueKey('onboarding-next')));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('cover timeline track is visible on the light background',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: ReviewVideoTimeline(
        position: const Duration(seconds: 2),
        duration: const Duration(seconds: 20),
        enabled: true,
        onSeekStart: (_) {},
        onSeekChanged: (_) {},
        onSeekEnd: (_) {},
      ),
    )));
    await tester.pumpAndSettle();

    final theme = tester
        .widget<SliderTheme>(find.ancestor(
            of: find.byType(Slider), matching: find.byType(SliderTheme)).first)
        .data;
    expect(theme.inactiveTrackColor, isNot(AppTheme.borderSoft));
    expect(theme.inactiveTrackColor, AppTheme.accent.withValues(alpha: 0.24));
  });

  testWidgets('a subtle notice is a quiet line, not a tinted box',
      (tester) async {
    await tester.pumpWidget(_app(const Scaffold(
      body: PostDeeNotice(
        key: ValueKey('notice'),
        message: 'Keep this screen open',
        icon: Icons.info_outline,
        subtle: true,
      ),
    )));

    final boxes = find.descendant(
        of: find.byKey(const ValueKey('notice')),
        matching: find.byWidgetPredicate((widget) =>
            widget is DecoratedBox &&
            (widget.decoration as BoxDecoration?)?.color != null));
    expect(boxes, findsNothing);
    expect(find.text('Keep this screen open'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Keep this screen open')).style?.color,
        AppTheme.labelText.color);
    // Text only: small icons before quiet lines looked cluttered and AI-made
    // (owner decision 2026-12-01).
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('a subtle notice given a colour tints its text',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: PostDeeNotice(
        key: const ValueKey('notice'),
        message: 'Draft opened',
        icon: Icons.check_circle_outline,
        color: AppTheme.successInk,
        subtle: true,
      ),
    )));

    expect(find.byType(Icon), findsNothing);
    expect(tester.widget<Text>(find.text('Draft opened')).style?.color,
        AppTheme.successInk);
    final boxes = find.descendant(
        of: find.byKey(const ValueKey('notice')),
        matching: find.byWidgetPredicate((widget) =>
            widget is DecoratedBox &&
            (widget.decoration as BoxDecoration?)?.color != null));
    expect(boxes, findsNothing);
  });

  testWidgets('a boxed notice keeps its icon', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(
      body: PostDeeNotice(message: 'Could not load', icon: Icons.error_outline),
    )));

    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });
}
