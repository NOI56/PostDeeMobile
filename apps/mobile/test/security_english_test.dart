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
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/security_info_screen.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _englishTexts = [
  'PostDee protects your account and data.',
  'Email and Google sign-in are handled by an external authentication '
      'service. The app does not store your password.',
  'Social account connections are stored securely on the server.',
  'AI service secret keys stay on the server and are never included in the '
      'app.',
  'If you notice suspicious activity, contact postdee.support@gmail.com.',
  'Chat with the team',
];

const _thaiTexts = [
  'PostDee ดูแลความปลอดภัยของบัญชีและข้อมูลของคุณ',
  'การเข้าสู่ระบบด้วยอีเมลหรือ Google จัดการผ่านบริการยืนยันตัวตนภายนอก '
      'และแอปไม่เก็บรหัสผ่านของคุณ',
  'การเชื่อมต่อบัญชีโซเชียลถูกเก็บอย่างปลอดภัยบนเซิร์ฟเวอร์',
  'รหัสลับของระบบ AI อยู่ฝั่งเซิร์ฟเวอร์เท่านั้น ไม่อยู่ในแอป',
  'หากพบกิจกรรมที่น่าสงสัย ติดต่อ postdee.support@gmail.com',
  'แชทกับทีมงาน',
];

class _Api extends PostDeeApiClient {
  int channelReads = 0;
  int subscriptionReads = 0;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    channelReads++;
    return const [];
  }

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    subscriptionReads++;
    return const SubscriptionStatusResult(
      userId: 'security-owner',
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
      throw StateError('Reading Security must not save a profile draft');

  @override
  Future<void> clear() async =>
      throw StateError('Reading Security must not clear a profile draft');
}

class _Fixture {
  _Fixture({
    Locale locale = const Locale('en'),
    this.dark = false,
    this.scale = 1,
    this.withDelegate = true,
  })  : language = PostDeeLanguageController(initialLocale: locale),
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
  final boundaryKey = GlobalKey();
  int accountActions = 0;
  int supportOpens = 0;

  Widget app({Widget? home}) => AnimatedBuilder(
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
            key: boundaryKey,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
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
      );

  Future<void> mount(WidgetTester tester, {Widget? home}) async {
    await tester.runAsync(_loadFonts);
    await tester.pumpWidget(app(home: home));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    final label = withDelegate && language.locale?.languageCode == 'en'
        ? 'Security'
        : 'ความปลอดภัย';
    await tester.scrollUntilVisible(
      find.text(label),
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(find.byType(SecurityInfoScreen), findsOneWidget);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    language.dispose();
    theme.dispose();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final output = Platform.environment['POSTDEE_SECURITY_ENGLISH_PREVIEW_DIR'];
    if (output == null || output.isEmpty) return;
    final boundary =
        boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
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
  final fonts = FontLoader('Anuphan');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    fonts.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
  }
  await fonts.load();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
      .load();
  _fontsLoaded = true;
}

Finder get _securityScroll => find
    .descendant(
        of: find.byType(SecurityInfoScreen),
        matching: find.byType(Scrollable))
    .first;

Iterable<String> testerTexts() => [
      for (final element in find.byType(Text).evaluate())
        (element.widget as Text).data ?? '',
      for (final element in find.byType(SelectableText).evaluate())
        (element.widget as SelectableText).data ?? '',
    ];

/// Scrolls the page through and returns every string it showed.
Future<Set<String>> _readPage(WidgetTester tester) async {
  final position = tester.state<ScrollableState>(_securityScroll).position;
  position.jumpTo(0);
  await tester.pumpAndSettle();
  final seen = <String>{};
  while (true) {
    seen.addAll(testerTexts());
    if (position.pixels >= position.maxScrollExtent) break;
    position
        .jumpTo((position.pixels + 200).clamp(0.0, position.maxScrollExtent));
    await tester.pumpAndSettle();
  }
  position.jumpTo(0);
  await tester.pumpAndSettle();
  return seen;
}

Future<void> _expectEnglish(WidgetTester tester) async {
  expect(find.text('Security'), findsOneWidget);
  final seen = await _readPage(tester);
  for (final text in _englishTexts) {
    expect(seen, contains(text));
  }
  for (final text in seen) {
    expect(text, isNot(matches(RegExp(r'[฀-๿]'))));
    expect(text, isNot(contains('token')));
  }
}

Future<void> _expectThai(WidgetTester tester) async {
  expect(find.text('ความปลอดภัย'), findsOneWidget);
  final seen = await _readPage(tester);
  for (final text in _thaiTexts) {
    expect(seen, contains(text));
  }
  for (final text in seen) {
    expect(text, isNot(contains('โทเคน')));
    expect(text, isNot(contains('คีย์ลับ')));
    expect(text, isNot(contains('PostDee protects')));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'existing_setting': 'keep'});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'security-owner',
      idToken: 'fixture-token',
      email: 'seller@example.com',
      emailVerified: true,
    ));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets('Security opened from English Account translates every point',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    await _expectEnglish(tester);
    expect(find.byType(LegalDocumentScreen), findsNothing);
    for (final icon in [
      Icons.lock_outline,
      Icons.link_outlined,
      Icons.key_outlined,
    ]) {
      expect(find.byIcon(icon), findsOneWidget);
    }
    expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await f.close(tester);
  });

  testWidgets('Thai Security keeps every original claim in plain words',
      (tester) async {
    final f = _Fixture(locale: const Locale('th'));
    await f.mount(tester);
    await f.open(tester);
    await _expectThai(tester);
    await f.close(tester);
  });

  testWidgets('Security defaults to Thai without the app localization delegate',
      (tester) async {
    final f = _Fixture(withDelegate: false);
    await f.mount(tester, home: SecurityInfoScreen(onContactTeam: () {}));
    await _expectThai(tester);
    await f.close(tester);
  });

  testWidgets('Security follows locale changes while the same route is open',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    await _expectEnglish(tester);
    final route =
        ModalRoute.of(tester.element(find.byType(SecurityInfoScreen)));
    f.language.setLocale(const Locale('th'));
    await tester.pumpAndSettle();
    await _expectThai(tester);
    f.language.setLocale(const Locale('en'));
    await tester.pumpAndSettle();
    await _expectEnglish(tester);
    expect(ModalRoute.of(tester.element(find.byType(SecurityInfoScreen))),
        same(route));
    await f.close(tester);
  });

  testWidgets('Back and reopen keep the account, settings and profile intact',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    final session = PostDeeAuthSessionStore.instance.session;
    final reads = (f.api.channelReads, f.api.subscriptionReads, f.drafts.reads);
    for (var visit = 0; visit < 2; visit++) {
      await f.open(tester);
      await _expectEnglish(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SecurityInfoScreen), findsNothing);
      expect(find.byType(ProfileScreen), findsOneWidget);
    }
    expect(PostDeeAuthSessionStore.instance.session, same(session));
    expect(
        (f.api.channelReads, f.api.subscriptionReads, f.drafts.reads), reads);
    expect(f.accountActions, 0);
    expect(f.supportOpens, 0);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), {'existing_setting'});
    expect(preferences.getString('existing_setting'), 'keep');
    expect(tester.takeException(), isNull);
    await f.close(tester);
  });

  testWidgets('Security contact button opens the support chat',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    final button = find.byKey(const ValueKey('security-contact-team'));
    await tester.scrollUntilVisible(button, 200, scrollable: _securityScroll);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(
        find.descendant(of: button, matching: find.text('Chat with the team')),
        findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(f.supportOpens, 1);
    expect(f.accountActions, 0);
    await f.close(tester);
  });

  testWidgets('Screen reader can read English Security and use Back',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final f = _Fixture();
    try {
      await f.mount(tester);
      await f.open(tester);
      expect(find.bySemanticsLabel('Security'), findsOneWidget);
      expect(find.bySemanticsLabel(_englishTexts[0]), findsOneWidget);
      expect(find.bySemanticsLabel(_englishTexts[1]), findsOneWidget);
      expect(find.bySemanticsLabel('Back').hitTestable(), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SecurityInfoScreen), findsNothing);
      await f.close(tester);
    } finally {
      semantics.dispose();
    }
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets(
          'Security is readable at ${scale}x in ${dark ? 'dark' : 'light'}',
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
        final title = find.text('Security');
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)).first,
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.getRect(title).right,
            lessThanOrEqualTo(tester.view.physicalSize.width));
        await f.capture(
            tester, 'security-${dark ? 'dark' : 'light'}-${scale}x');
        final position =
            tester.state<ScrollableState>(_securityScroll).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        for (final key in ['security-support-email', 'security-contact-team']) {
          final rect = tester.getRect(find.byKey(ValueKey(key)));
          expect(
              rect.bottom, lessThanOrEqualTo(tester.view.physicalSize.height));
          expect(rect.right, lessThanOrEqualTo(tester.view.physicalSize.width));
        }
        await f.capture(
            tester, 'security-${dark ? 'dark' : 'light'}-${scale}x-bottom');
        final back = find.byType(BackButton).hitTestable();
        expect(back, findsOneWidget);
        expect(tester.getSize(back).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.byType(SecurityInfoScreen), findsNothing);
        expect(tester.takeException(), isNull);
        await f.close(tester);
      });
    }
  }

  testWidgets('Documents without English copy keep their original content',
      (tester) async {
    for (final document in [
      const LegalDocument(title: 'เอกสารเดิม', body: 'ข้อความเดิม'),
    ]) {
      final f = _Fixture();
      await f.mount(tester, home: LegalDocumentScreen(document: document));
      expect(find.text(document.title), findsOneWidget);
      expect(find.text(document.body), findsOneWidget);
      expect(tester.takeException(), isNull);
      await f.close(tester);
    }
  });

  testWidgets(
      'An optional translation falls back separately for title and body',
      (tester) async {
    for (final document in [
      const LegalDocument(
        title: 'หัวข้อเดิม',
        body: 'ข้อความเดิม',
        englishTitle: 'Translated heading',
      ),
      const LegalDocument(
        title: 'หัวข้อเดิม',
        body: 'ข้อความเดิม',
        englishBody: 'Translated content',
      ),
    ]) {
      final f = _Fixture();
      await f.mount(tester, home: LegalDocumentScreen(document: document));
      expect(
          find.text(document.englishTitle ?? document.title), findsOneWidget);
      expect(find.text(document.englishBody ?? document.body), findsOneWidget);
      expect(tester.takeException(), isNull);
      await f.close(tester);
    }
  });
}
