import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/legal/help_screen.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/security_info_screen.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends PostDeeApiClient {
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      const [];

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      const SubscriptionStatusResult(
        userId: 'help-owner',
        plan: 'BASIC',
        status: 'INACTIVE',
        canSchedule: false,
        canUseAiCaptions: false,
        canUseAnalytics: false,
      );
}

bool _fontsLoaded = false;
Future<void> _loadFonts() async {
  if (_fontsLoaded) return;
  final font = FontLoader('Anuphan');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    font.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
  }
  await font.load();
  _fontsLoaded = true;
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Locale locale = const Locale('en'),
  bool dark = false,
  double scale = 1,
  bool reduceMotion = false,
}) async {
  await tester.runAsync(_loadFonts);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: reduceMotion,
      ),
      child: child!,
    ),
    home: home,
  ));
  await tester.pumpAndSettle();
}

Finder _question(int i) => find.byKey(ValueKey('help-faq-$i'));
Finder _answer(int i) => find.byKey(ValueKey('help-faq-answer-$i'));

Finder _scrollOf(Type screen) => find
    .descendant(of: find.byType(screen), matching: find.byType(Scrollable))
    .first;

/// Scrolls [screen] from top to bottom, failing on any overflow or clipped
/// text along the way.
Future<void> _walkPage(WidgetTester tester, Type screen) async {
  final position = tester.state<ScrollableState>(_scrollOf(screen)).position;
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  while (true) {
    for (final element in find
        .descendant(of: find.byType(screen), matching: find.byType(Text))
        .evaluate()) {
      final box = element.renderObject! as RenderBox;
      if (!box.attached || !box.hasSize) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      expect(rect.left, greaterThanOrEqualTo(-0.5));
      expect(rect.right, lessThanOrEqualTo(width + 0.5));
    }
    expect(tester.takeException(), isNull);
    if (position.pixels >= position.maxScrollExtent) break;
    position
        .jumpTo((position.pixels + 200).clamp(0.0, position.maxScrollExtent));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.light));

  testWidgets('FAQ rows start collapsed, expand on tap and collapse again',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pump(tester, HelpScreen(onContactTeam: () {}));
      for (var i = 0; i < HelpContent.faq.length; i++) {
        expect(_answer(i), findsNothing);
        expect(
            tester.getSemantics(_question(i)),
            isSemantics(
                isButton: true, hasExpandedState: true, isExpanded: false));
        expect(tester.getSize(_question(i)).height, greaterThanOrEqualTo(48));
      }

      await tester.ensureVisible(_question(0));
      await tester.tap(_question(0));
      await tester.pumpAndSettle();
      expect(_answer(0), findsOneWidget);
      expect(_answer(1), findsNothing, reason: 'rows open independently');
      expect(tester.getSemantics(_question(0)),
          isSemantics(hasExpandedState: true, isExpanded: true));
      final chevron = tester.widget<AnimatedRotation>(find.descendant(
          of: _question(0), matching: find.byType(AnimatedRotation)));
      expect(chevron.turns, .5);

      await tester.tap(_question(0));
      await tester.pumpAndSettle();
      expect(_answer(0), findsNothing);
      expect(tester.getSemantics(_question(0)),
          isSemantics(hasExpandedState: true, isExpanded: false));
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('opening an answer animates when motion is allowed',
      (tester) async {
    await _pump(tester, HelpScreen(onContactTeam: () {}));
    await tester.tap(_question(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
    expect(find.byType(AnimatedSize), findsNWidgets(HelpContent.faq.length));
    await tester.pumpAndSettle();
    expect(_answer(1), findsOneWidget);
  });

  testWidgets('reduced motion opens an answer at once without animating',
      (tester) async {
    await _pump(tester, HelpScreen(onContactTeam: () {}), reduceMotion: true);
    expect(find.byType(AnimatedSize), findsNothing);
    await tester.tap(_question(1));
    await tester.pump();
    expect(_answer(1), findsOneWidget);
    // The tap ripple may still run, so compare layout instead: the answer
    // and the chevron are already where they end up after settling.
    final firstFrame = tester.getRect(_answer(1));
    final chevron = tester.widget<AnimatedRotation>(find.descendant(
        of: _question(1), matching: find.byType(AnimatedRotation)));
    expect(chevron.duration, Duration.zero);
    expect(firstFrame.height, greaterThan(0));
    await tester.pumpAndSettle();
    expect(tester.getRect(_answer(1)), firstFrame);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Help hides the contact button when no chat is available',
      (tester) async {
    await _pump(tester, const HelpScreen());
    expect(find.byKey(const ValueKey('help-contact-team')), findsNothing);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('help-support-email')), 200,
        scrollable: _scrollOf(HelpScreen));
    expect(find.text('Or email postdee.support@gmail.com'), findsOneWidget);
  });

  for (final locale in const [Locale('th'), Locale('en')]) {
    for (final dark in [false, true]) {
      final name = '${locale.languageCode} ${dark ? 'dark' : 'light'}';
      testWidgets('Help fits 320 dp at text scale 2.0 ($name)',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _pump(tester, HelpScreen(onContactTeam: () {}),
            locale: locale, dark: dark, scale: 2);
        for (var i = 0; i < HelpContent.faq.length; i++) {
          await tester.scrollUntilVisible(_question(i), 120,
              scrollable: _scrollOf(HelpScreen));
          await tester.ensureVisible(_question(i));
          await tester.pumpAndSettle();
          await tester.tap(_question(i));
          await tester.pumpAndSettle();
          expect(_answer(i), findsOneWidget);
        }
        tester
            .state<ScrollableState>(_scrollOf(HelpScreen))
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        await _walkPage(tester, HelpScreen);
        expect(find.byKey(const ValueKey('help-contact-team')), findsOneWidget);
      });

      testWidgets('Security fits 320 dp at text scale 2.0 ($name)',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _pump(tester, SecurityInfoScreen(onContactTeam: () {}),
            locale: locale, dark: dark, scale: 2);
        await _walkPage(tester, SecurityInfoScreen);
        expect(
            find.byKey(const ValueKey('security-contact-team')), findsOneWidget);
      });
    }
  }

  testWidgets('Privacy and Terms still open the plain legal document',
      (tester) async {
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: 'help-owner',
        idToken: 'fixture-token',
        email: 'seller@example.com',
        emailVerified: true));
    addTearDown(PostDeeAuthSessionStore.instance.clear);
    final language =
        PostDeeLanguageController(initialLocale: const Locale('en'));
    final theme = PostDeeThemeController();
    addTearDown(language.dispose);
    addTearDown(theme.dispose);
    await _pump(
      tester,
      Scaffold(
        body: ProfileScreen(
          languageController: language,
          themeController: theme,
          apiClient: _Api(),
          onOpenTemplates: () {},
          onDeleteAccount: () {},
          onOpenSupportChat: () {},
        ),
      ),
    );
    for (final (label, document) in [
      ('Privacy policy', PostDeeLegalDocuments.privacyPolicy),
      ('Terms of service', PostDeeLegalDocuments.termsOfService),
    ]) {
      await tester.scrollUntilVisible(find.text(label), 250,
          scrollable: find.byType(Scrollable).first, maxScrolls: 40);
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<LegalDocumentScreen>(find.byType(LegalDocumentScreen))
              .document,
          same(document));
      expect(find.byType(HelpScreen), findsNothing);
      expect(find.byType(SecurityInfoScreen), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
