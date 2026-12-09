import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _englishVisible = [
  'Getting started',
  'Choose the video you want to post.',
  'Select the channels you want to post to.',
  'Post now or schedule your post in the calendar.',
  'Frequently asked questions',
  'How do the free credits work?',
  'Can I schedule posts?',
  "Why can't I watch an older post's video in the app?",
  'Contact the team',
  'Chat with the team',
  'Or email postdee.support@gmail.com',
];

const _englishAnswers = [
  ('Verify your phone number to get 5 post credits and 5 AI caption credits, '
      'once. They last 30 days from the day you get them. Whatever is left '
      'then expires, and nothing refills each month. Each phone number gets '
      'them only once. To keep posting, subscribe to a plan. Each channel uses '
      '1 post credit.'),
  'Yes, on a paid plan: Starter up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Basic cannot schedule.',
  ("PostDee deletes its copy of a post's video and cover about 7 days "
      'after the post finished. The video on the channels you posted '
      'to stays there. To post again, choose the video from your phone.'),
];

const _thaiVisible = [
  'เริ่มต้นใช้งาน',
  'เลือกคลิปที่ต้องการโพสต์',
  'เลือกช่องทางที่จะโพสต์',
  'โพสต์ทันที หรือ ตั้งเวลาไว้ในปฏิทิน',
  'คำถามที่พบบ่อย',
  'เครดิตฟรีคิดอย่างไร?',
  'ตั้งเวลาโพสต์ได้ไหม?',
  'ทำไมดูคลิปของโพสต์เก่าในแอปไม่ได้?',
  'ติดต่อทีมงาน',
  'แชทกับทีมงาน',
  'หรืออีเมล postdee.support@gmail.com',
];

const _thaiAnswers = [
  ('ยืนยันเบอร์โทรแล้วรับ 5 เครดิตโพสต์และ 5 เครดิตแคปชั่น AI ครั้งเดียว '
      'ใช้ได้ 30 วันนับจากวันที่รับ ที่เหลือจะหมดอายุและไม่เติมใหม่ทุกเดือน '
      'หนึ่งเบอร์รับได้ครั้งเดียว อยากโพสต์ต่อให้สมัครแพ็กเกจ '
      'ส่ง 1 ช่องทางใช้ 1 เครดิตโพสต์'),
  'ได้ เมื่อใช้แพ็กเกจแบบชำระเงิน: Starter ตั้งล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน (Basic ตั้งเวลาไม่ได้)',
  ('PostDee ลบสำเนาคลิปและหน้าปกของโพสต์ประมาณ 7 วันหลังโพสต์เสร็จ '
      'คลิปบนช่องทางที่โพสต์แล้วยังอยู่ตามเดิม '
      'ถ้าต้องการโพสต์อีกครั้ง ให้เลือกคลิปจากเครื่องของคุณ'),
];

class _Api extends PostDeeApiClient {
  int reads = 0;
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    reads++;
    return const [];
  }

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    reads++;
    return const SubscriptionStatusResult(
      userId: 'help-owner',
      plan: 'BASIC',
      status: 'INACTIVE',
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    );
  }
}

class _Drafts implements ProfileDraftStore {
  int reads = 0;
  @override
  Future<ProfileDraft?> load() async {
    reads++;
    return null;
  }

  @override
  Future<void> save(ProfileDraft draft) async =>
      throw StateError('Reading Help must not save a profile draft');
  @override
  Future<void> clear() async =>
      throw StateError('Reading Help must not clear a profile draft');
}

class _Fixture {
  _Fixture(
      {Locale locale = const Locale('en'),
      this.dark = false,
      this.scale = 1,
      this.withDelegate = true})
      : language = PostDeeLanguageController(initialLocale: locale),
        theme = PostDeeThemeController(
          initialMode: dark ? ThemeMode.dark : ThemeMode.light,
        );

  final PostDeeLanguageController language;
  final PostDeeThemeController theme;
  final bool dark;
  final double scale;
  final bool withDelegate;
  final api = _Api();
  final drafts = _Drafts();
  final boundary = GlobalKey();
  int supportOpens = 0;
  int accountActions = 0;

  Future<void> mount(WidgetTester tester, {Widget? home}) async {
    await tester.runAsync(_loadFonts);
    await tester.pumpWidget(AnimatedBuilder(
      animation: language,
      builder: (_, __) => MaterialApp(
        locale: language.locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: [
          if (withDelegate) PostDeeLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => RepaintBoundary(
          key: boundary,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: child!,
          ),
        ),
        home: home ??
            Scaffold(
              body: ProfileScreen(
                languageController: language,
                themeController: theme,
                apiClient: api,
                profileDraftStore: drafts,
                onOpenTemplates: () => accountActions++,
                onDeleteAccount: () => accountActions++,
                onSignOut: () => accountActions++,
                onOpenSupportChat: () => supportOpens++,
              ),
            ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    final label = language.locale?.languageCode == 'en' ? 'Help' : 'ช่วยเหลือ';
    await tester.scrollUntilVisible(find.text(label), 250,
        scrollable: find.byType(Scrollable).first, maxScrolls: 40);
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(find.byType(HelpScreen), findsOneWidget);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    language.dispose();
    theme.dispose();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final output = Platform.environment['POSTDEE_HELP_ENGLISH_PREVIEW_DIR'];
    if (output == null || output.isEmpty) return;
    final render =
        boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage(pixelRatio: 1);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(output).create(recursive: true);
        await File('$output/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }
}

bool _fontsLoaded = false;
Future<void> _loadFonts() async {
  if (_fontsLoaded) return;
  final font = FontLoader('Anuphan');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    font.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
  }
  await font.load();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
      .load();
  _fontsLoaded = true;
}

Finder get _helpScroll => find.descendant(
    of: find.byType(HelpScreen), matching: find.byType(Scrollable)).first;

Iterable<String> _shownTexts(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        text.data ?? '',
      for (final text
          in tester.widgetList<SelectableText>(find.byType(SelectableText)))
        text.data ?? '',
    ];

/// Opens every question and checks every string, scrolling the page through.
Future<void> _expectAll(
    WidgetTester tester, List<String> visible, List<String> answers) async {
  for (var i = 0; i < answers.length; i++) {
    final question = find.byKey(ValueKey('help-faq-$i'));
    await tester.scrollUntilVisible(question, 120, scrollable: _helpScroll);
    await tester.ensureVisible(question);
    await tester.pumpAndSettle();
    if (find.byKey(ValueKey('help-faq-answer-$i')).evaluate().isEmpty) {
      await tester.tap(question);
      await tester.pumpAndSettle();
    }
    expect(
        tester.widget<Text>(find.byKey(ValueKey('help-faq-answer-$i'))).data,
        answers[i]);
  }
  final position = tester.state<ScrollableState>(_helpScroll).position;
  position.jumpTo(0);
  await tester.pumpAndSettle();
  final seen = <String>{};
  while (true) {
    seen.addAll(_shownTexts(tester));
    if (position.pixels >= position.maxScrollExtent) break;
    position
        .jumpTo((position.pixels + 200).clamp(0.0, position.maxScrollExtent));
    await tester.pumpAndSettle();
  }
  for (final text in visible) {
    expect(seen, contains(text));
  }
  position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _expectEnglish(WidgetTester tester) async {
  expect(find.text('Help'), findsOneWidget);
  await _expectAll(tester, _englishVisible, _englishAnswers);
  for (final text in _shownTexts(tester)) {
    expect(text, isNot(matches(RegExp(r'[฀-๿]'))));
  }
  expect(find.textContaining('Need help?'), findsNothing);
}

Future<void> _expectThai(WidgetTester tester) async {
  expect(find.text('ช่วยเหลือ'), findsOneWidget);
  await _expectAll(tester, _thaiVisible, _thaiAnswers);
  for (final text in _shownTexts(tester)) {
    // The page's word for the allowance is เครดิตโพสต์, never โควตา.
    expect(text, isNot(contains('โควตา')));
    expect(text, isNot(contains('ต้องการความช่วยเหลือใช่ไหม?')));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'existing_setting': 'keep'});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
        userId: 'help-owner',
        idToken: 'fixture-token',
        email: 'seller@example.com',
        emailVerified: true));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets(
      'English Account opens Help with all steps, quota rules and contact details',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    await _expectEnglish(tester);
    expect(find.byType(LegalDocumentScreen), findsNothing);
    expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await f.close(tester);
  });

  testWidgets('Thai Help keeps every original fact and says เครดิตโพสต์',
      (tester) async {
    final f = _Fixture(locale: const Locale('th'));
    await f.mount(tester);
    await f.open(tester);
    await _expectThai(tester);
    expect(find.text('Getting started'), findsNothing);
    await f.close(tester);
  });

  testWidgets('Open Help follows language changes without replacing its route',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    final route = ModalRoute.of(tester.element(find.byType(HelpScreen)));
    await f.language.setLocale(const Locale('th'));
    await tester.pumpAndSettle();
    await _expectThai(tester);
    await f.language.setLocale(const Locale('en'));
    await tester.pumpAndSettle();
    await _expectEnglish(tester);
    expect(
        ModalRoute.of(tester.element(find.byType(HelpScreen))), same(route));
    await f.close(tester);
  });

  testWidgets(
      'Reading Help and returning twice keeps account data and settings intact',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    final session = PostDeeAuthSessionStore.instance.session;
    final reads = (f.api.reads, f.drafts.reads);
    for (var visit = 0; visit < 2; visit++) {
      await f.open(tester);
      await _expectEnglish(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(HelpScreen), findsNothing);
      expect(find.byType(ProfileScreen), findsOneWidget);
    }
    expect(PostDeeAuthSessionStore.instance.session, same(session));
    expect((f.api.reads, f.drafts.reads), reads);
    expect(f.accountActions, 0);
    expect(f.supportOpens, 0);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), {'existing_setting'});
    expect(preferences.getString('existing_setting'), 'keep');
    await f.close(tester);
  });

  testWidgets('Help contact button opens the same support chat as Account',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    final button = find.byKey(const ValueKey('help-contact-team'));
    await tester.scrollUntilVisible(button, 200, scrollable: _helpScroll);
    expect(
        find.descendant(of: button, matching: find.text('Chat with the team')),
        findsOneWidget);
    expect(f.supportOpens, 0);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(f.supportOpens, 1);
    expect(f.accountActions, 0);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chat with the team'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat with the team'));
    await tester.pumpAndSettle();
    expect(f.supportOpens, 2);
    await f.close(tester);
  });

  testWidgets('Screen readers can read English Help and activate Back',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final f = _Fixture();
    try {
      await f.mount(tester);
      await f.open(tester);
      expect(find.bySemanticsLabel('Help'), findsOneWidget);
      expect(find.bySemanticsLabel('Getting started'), findsOneWidget);
      expect(
          tester.getSemantics(find.byKey(const ValueKey('help-faq-0'))),
          isSemantics(
              label: 'How do the free credits work?',
              isButton: true,
              hasExpandedState: true,
              isExpanded: false));
      await tester.tap(find.bySemanticsLabel('Back').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(HelpScreen), findsNothing);
      await f.close(tester);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'Help falls back to original Thai without the app localization delegate',
      (tester) async {
    final f = _Fixture(withDelegate: false);
    await f.mount(tester, home: HelpScreen(onContactTeam: () {}));
    await _expectThai(tester);
    await f.close(tester);
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('Help is readable at ${scale}x in ${dark ? 'dark' : 'light'}',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize =
            scale == 1 ? const Size(390, 844) : const Size(320, 740);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final f = _Fixture(dark: dark, scale: scale);
        await f.mount(tester);
        await f.open(tester);
        await _expectEnglish(tester);
        await f.capture(tester, 'help-${dark ? 'dark' : 'light'}-${scale}x');
        final position = tester.state<ScrollableState>(_helpScroll).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        final email = find.byKey(const ValueKey('help-support-email'));
        expect(tester.getRect(email).bottom,
            lessThanOrEqualTo(tester.view.physicalSize.height));
        expect(tester.getRect(email).right,
            lessThanOrEqualTo(tester.view.physicalSize.width));
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
            find.descendant(
                of: find.byType(HelpScreen),
                matching: find.byType(RichText)))) {
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        await f.capture(
            tester, 'help-${dark ? 'dark' : 'light'}-${scale}x-bottom');
        final back = find.byType(BackButton).hitTestable();
        expect(tester.getSize(back).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.byType(HelpScreen), findsNothing);
        expect(tester.takeException(), isNull);
        await f.close(tester);
      });
    }
  }

  test('Getting started numbers the steps in the order Create post asks',
      () {
    expect(HelpContent.steps.map((step) => step.english), [
      'Select the channels you want to post to.',
      'Choose the video you want to post.',
      'Post now or schedule your post in the calendar.',
    ]);
    expect(HelpContent.steps.map((step) => step.thai), [
      'เลือกช่องทางที่จะโพสต์',
      'เลือกคลิปที่ต้องการโพสต์',
      'โพสต์ทันที หรือ ตั้งเวลาไว้ในปฏิทิน',
    ]);
  });
}
