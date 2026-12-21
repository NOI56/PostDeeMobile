import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_account_type_sheet.dart';
import 'package:postdee_mobile/features/platforms/facebook_page_help.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/line_break_expectations.dart';

// Owner pick 2026-12-16: Connect asks which kind of Instagram or Facebook
// account the seller has before anything is requested. Professional
// Instagram, Instagram through Facebook and a Facebook Page go on to the
// connection page; a personal Instagram opens the steps to switch to
// professional; a Facebook profile or group explains that PostDee posts
// only to Pages.

Finder _key(String value) => find.byKey(ValueKey(value));

final _sheet = _key('connect-account-type-sheet');
final _picker = _key('connect-account-type-picker');
final _details = _key('connect-account-type-details');
final _close = _key('connect-account-type-close');
final _professional = _key('connect-account-type-professional');
final _personal = _key('connect-account-type-personal');
final _throughFacebook = _key('connect-account-type-through-facebook');
final _forgotPassword = _key('connect-account-type-forgot-password');
final _where = _key('connect-account-type-where');
final _page = _key('connect-account-type-page');
final _profile = _key('connect-account-type-profile');
final _group = _key('connect-account-type-group');
final _createPage = _key('connect-account-type-create-page');
final _pageOnly = _key('connect-account-type-page-only');
final _pageOnlyConnect = _key('connect-account-type-page-only-connect');
final _pageOnlyCreate = _key('connect-account-type-page-only-create');
final _pageOnlyBack = _key('connect-account-type-page-only-back');
final _otherAccountNote = _key('connect-account-type-other-account-note');

const _otherInstagramThai =
    'ใช้บัญชี Instagram ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Instagram ในเบราว์เซอร์ก่อน';
const _otherFacebookThai =
    'เลือกเพจที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าเพจอยู่ใน Facebook อีกบัญชี ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Facebook ในเบราว์เซอร์ก่อน';

class _Host extends StatefulWidget {
  const _Host({
    required this.platform,
    required this.anotherAccountSet,
    required this.offersFacebookLogin,
    this.offersReminder = false,
    this.addedKinds = const {},
  });

  final SocialPlatform platform;
  final bool anotherAccountSet;
  final bool offersFacebookLogin;
  final bool offersReminder;
  final Map<SocialPlatform, String?> addedKinds;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final results = <ConnectAccountType?>[];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: FilledButton(
            key: const ValueKey('open'),
            onPressed: () async {
              final type = await showConnectAccountTypeSheet(
                context: context,
                platform: widget.platform,
                connectsAnotherAccountSet: widget.anotherAccountSet,
                offersFacebookLogin: widget.offersFacebookLogin,
                offersReminder: widget.offersReminder,
                addedKinds: widget.addedKinds,
              );
              setState(() => results.add(type));
            },
            child: const Text('open'),
          ),
        ),
      );
}

Widget _app(
  SocialPlatform platform, {
  Locale locale = const Locale('th'),
  ThemeMode mode = ThemeMode.light,
  bool anotherAccountSet = false,
  bool offersFacebookLogin = false,
  bool reducedMotion = false,
  bool offersReminder = false,
  Map<SocialPlatform, String?> addedKinds = const {},
}) {
  AppTheme.applyThemeMode(mode);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: mode == ThemeMode.dark ? AppTheme.dark : AppTheme.light,
    builder: reducedMotion
        ? (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!)
        : null,
    home: _Host(
      platform: platform,
      anotherAccountSet: anotherAccountSet,
      offersFacebookLogin: offersFacebookLogin,
      offersReminder: offersReminder,
      addedKinds: addedKinds,
    ),
  );
}

List<ConnectAccountType?> _results(WidgetTester tester) =>
    tester.state<_HostState>(find.byType(_Host)).results;

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(_key('open'));
  await tester.pumpAndSettle();
}

Future<void> _loadAppFont(WidgetTester tester) async {
  await tester.runAsync(() async {
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
  });
}

class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final launches = <String>[];
  bool opens = true;

  @override
  get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add(url);
    return opens;
  }
}

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll('\u00a0', ' ');

/// The row's text, joiners removed, so a test reads what the seller reads.
Finder _rowText(Finder row, String value) => find.descendant(
    of: row,
    matching: find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') ==
                value,
        description: 'text "$value"'));

final _oneEach = _key('connect-account-type-one-each');

void main() {
  // One of each kind per account set (2026-12-18): a kind the set already
  // has shows as added with its account and cannot be chosen.
  group('kinds already in the set', () {
    testWidgets(
        'Instagram professional added: it and "through Facebook" share one '
        'slot, personal stays open', (tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(SocialPlatform.instagramReels,
          offersFacebookLogin: true,
          offersReminder: true,
          addedKinds: const {SocialPlatform.instagramReels: '@shop'}));
      await _open(tester);
      expect(_rowText(_professional, 'เพิ่มแล้ว · @shop'), findsOneWidget);
      expect(_rowText(_throughFacebook, 'เพิ่มแล้ว · @shop'), findsOneWidget);
      expect(
          find.descendant(
              of: _professional,
              matching: find.byIcon(Icons.check_circle_rounded)),
          findsOneWidget);
      expect(_oneEach, findsOneWidget);
      expect(
          _plain(tester
              .widget<Text>(find.descendant(
                  of: _oneEach, matching: find.byType(Text)))
              .data!),
          'แต่ละบัญชีเพิ่มได้อย่างละ 1 ถ้าต้องการเพิ่มอีก ใช้บัญชีอื่น');

      // Added rows do nothing.
      await _tap(tester, _professional);
      await _tap(tester, _throughFacebook);
      expect(_sheet, findsOneWidget);
      expect(_results(tester), isEmpty);

      // The personal account still becomes a reminder channel, and its
      // page offers no professional account the set already has.
      await _tap(tester, _personal);
      expect(_key('connect-account-type-reminder-PERSONAL'), findsOneWidget);
      expect(_key('connect-account-type-reminder-switch'), findsNothing);
      await _tap(tester, _key('connect-account-type-reminder-use'));
      expect(_results(tester), [ConnectAccountType.reminderPersonal]);
    });

    testWidgets('Instagram personal added leaves the professional open',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels,
          offersReminder: true,
          addedKinds: const {SocialPlatform.instagramPersonal: 'ร้านของฉัน'}));
      await _open(tester);
      expect(_rowText(_personal, 'เพิ่มแล้ว · ร้านของฉัน'), findsOneWidget);
      // No "can't post automatically" line on an added row.
      expect(
          _rowText(
              _personal, 'โพสต์อัตโนมัติไม่ได้ แต่ PostDee เตือนให้โพสต์ได้'),
          findsNothing);
      await _tap(tester, _personal);
      expect(_key('connect-account-type-reminder-PERSONAL'), findsNothing);
      await _tap(tester, _professional);
      expect(_results(tester), [ConnectAccountType.professional]);
    });

    testWidgets('Facebook: each added kind is marked, the others stay open',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.facebookReels,
          offersReminder: true,
          addedKinds: const {
            SocialPlatform.facebookReels: 'My Shop',
            SocialPlatform.facebookGroup: null,
          }));
      await _open(tester);
      expect(_rowText(_page, 'เพิ่มแล้ว · My Shop'), findsOneWidget);
      // Without a name the row says only that it is added.
      expect(_rowText(_group, 'เพิ่มแล้ว'), findsOneWidget);
      expect(_rowText(_profile, 'เพิ่มแล้ว'), findsNothing);
      expect(_oneEach, findsOneWidget);
      await _tap(tester, _group);
      expect(_key('connect-account-type-reminder-GROUP'), findsNothing);
      await _tap(tester, _profile);
      expect(_key('connect-account-type-reminder-PROFILE'), findsOneWidget);
      // The Page is already in the set: no "connect a Page instead".
      expect(_key('connect-account-type-reminder-page'), findsNothing);
      await _tap(tester, _key('connect-account-type-reminder-use'));
      expect(_results(tester), [ConnectAccountType.reminderProfile]);
    });

    testWidgets('nothing added: no note and every row open', (tester) async {
      await tester.pumpWidget(
          _app(SocialPlatform.facebookReels, offersReminder: true));
      await _open(tester);
      expect(_oneEach, findsNothing);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    });

    testWidgets('English', (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels,
          locale: const Locale('en'),
          offersReminder: true,
          addedKinds: const {SocialPlatform.instagramPersonal: 'my shop'}));
      await _open(tester);
      expect(_rowText(_personal, 'Added · my shop'), findsOneWidget);
      expect(
          _plain(tester
              .widget<Text>(find.descendant(
                  of: _oneEach, matching: find.byType(Text)))
              .data!),
          'Each account can have one of each. To add another, use another account.');
    });
  });

  group('Instagram', () {
    testWidgets('asks the account type and lists the two kinds',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels));
      await _open(tester);

      expect(_sheet, findsOneWidget);
      expect(findDisplayText('เชื่อมบัญชี Instagram Reels'), findsOneWidget);
      expect(findDisplayText('บัญชี Instagram ของคุณเป็นแบบไหน'), findsOneWidget);
      expect(findDisplayText('ดูว่าแต่ละแบบทำอะไรได้'), findsOneWidget);
      expect(_professional, findsOneWidget);
      expect(findDisplayText('มืออาชีพ'), findsOneWidget);
      expect(findDisplayText('บัญชีธุรกิจหรือครีเอเตอร์'), findsOneWidget);
      expect(_personal, findsOneWidget);
      expect(findDisplayText('ส่วนตัว'), findsOneWidget);
      expect(findDisplayText('บัญชีทั่วไปที่ยังไม่ได้เปลี่ยนประเภท'), findsOneWidget);
      expect(findDisplayText('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี'),
          findsOneWidget);
      expect(_forgotPassword, findsOneWidget);
      expect(
          findDisplayText(
              'จำรหัส Instagram ไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้าเข้าสู่ระบบเพื่อตั้งรหัสใหม่'),
          findsOneWidget);
      expect(findDisplayText('ดูประเภทบัญชีของฉันได้จากที่ไหน'), findsOneWidget);
      // The warning line is in the warning colour.
      final problem = tester.widget<Text>(
          findDisplayText('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี'));
      expect(problem.style?.color, AppTheme.warning);
      // Without the server's Facebook route there is no other way in.
      expect(_throughFacebook, findsNothing);
      expect(findDisplayText('หรือเชื่อมด้วยวิธีอื่น'), findsNothing);
      expect(_otherAccountNote, findsNothing);
      // Nothing Facebook-only.
      expect(_page, findsNothing);
      expect(_createPage, findsNothing);
    });

    testWidgets('professional goes on to Instagram\'s own sign-in',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels));
      await _open(tester);
      await _tap(tester, _professional);
      expect(_sheet, findsNothing);
      expect(_results(tester), [ConnectAccountType.professional]);
    });

    testWidgets('closing it chooses nothing', (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels));
      await _open(tester);
      await _tap(tester, _close);
      expect(_sheet, findsNothing);
      expect(_results(tester), [null]);
    });

    testWidgets('the Facebook route shows only where the server allows it',
        (tester) async {
      await tester.pumpWidget(
          _app(SocialPlatform.instagramReels, offersFacebookLogin: true));
      await _open(tester);
      expect(findDisplayText('หรือเชื่อมด้วยวิธีอื่น'), findsOneWidget);
      expect(_throughFacebook, findsOneWidget);
      expect(findDisplayText('ผ่าน Facebook'), findsOneWidget);
      expect(findDisplayText('สำหรับ Instagram ที่ผูกกับเพจ Facebook'),
          findsOneWidget);
      await _tap(tester, _throughFacebook);
      expect(_sheet, findsNothing);
      expect(_results(tester), [ConnectAccountType.throughFacebook]);
    });

    testWidgets('the toggle shows and hides what each kind does',
        (tester) async {
      await tester.pumpWidget(
          _app(SocialPlatform.instagramReels, offersFacebookLogin: true));
      await _open(tester);
      const details = [
        'PostDee โพสต์และตั้งเวลาโพสต์ Reels ให้อัตโนมัติ',
        'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram แล้วกดอนุญาต',
        'Instagram ไม่เปิดให้แอปอื่นโพสต์ลงบัญชีส่วนตัว',
        'เปลี่ยนในแอป Instagram ประมาณ 1 นาที ผู้ติดตามและโพสต์เดิมอยู่ครบ',
        'โพสต์อัตโนมัติได้เหมือนแบบมืออาชีพ',
        'เข้าสู่ระบบด้วย Facebook แล้วเลือกเพจที่ผูกกับ Instagram',
      ];
      for (final line in details) {
        expect(findDisplayText(line), findsNothing, reason: line);
      }
      await _tap(tester, _details);
      for (final line in details) {
        expect(findDisplayText(line), findsOneWidget, reason: line);
      }
      expect(findDisplayText('ซ่อนรายละเอียด'), findsOneWidget);
      expect(findDisplayText('ดูว่าแต่ละแบบทำอะไรได้'), findsNothing);
      await _tap(tester, _details);
      for (final line in details) {
        expect(findDisplayText(line), findsNothing, reason: line);
      }
      expect(findDisplayText('ดูว่าแต่ละแบบทำอะไรได้'), findsOneWidget);
      expect(_results(tester), isEmpty);
    });

    testWidgets(
        'personal shows the switching steps in the same sheet, and connecting '
        'there goes on as professional', (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels));
      await _open(tester);
      await _tap(tester, _personal);
      // The same sheet changes its page; no second sheet slides up
      // (owner request 2026-12-21).
      expect(_key('instagram-pro-guide'), findsNothing);
      expect(_sheet, findsOneWidget);
      expect(_picker, findsNothing);
      expect(_key('connect-account-type-pro-steps'), findsOneWidget);
      expect(_key('instagram-pro-guide-steps'), findsOneWidget);
      expect(_key('instagram-pro-guide-step-5'), findsOneWidget);
      expect(findDisplayText('เปลี่ยนเสร็จแล้ว เชื่อมต่อ Instagram'),
          findsOneWidget);

      // Back returns to the picker in the same sheet.
      await _tap(tester, _key('instagram-pro-guide-back'));
      expect(_picker, findsOneWidget);
      expect(_key('instagram-pro-guide-steps'), findsNothing);
      expect(_results(tester), isEmpty);

      await _tap(tester, _personal);
      await _tap(tester, _key('instagram-pro-guide-connect'));
      expect(_sheet, findsNothing);
      expect(_results(tester), [ConnectAccountType.professional]);
    });

    testWidgets(
        'rows that cannot post automatically say what the seller can do '
        '(2026-12-21)', (tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // Reminders off: a Facebook profile or group points to a Page.
      await tester.pumpWidget(_app(SocialPlatform.facebookReels));
      await _open(tester);
      expect(findDisplayText('โพสต์อัตโนมัติไม่ได้ ใช้เพจแทนได้'), findsNWidgets(2));
      await _tap(tester, _details);
      expect(
          findDisplayText(
              'ถ้าอยากให้ PostDee โพสต์ให้ สร้างเพจได้ฟรี แล้วเชื่อมเพจแทน'),
          findsNWidgets(2));
      await _tap(tester, _close);

      // Reminders on: they say PostDee can remind the seller, and how.
      await tester.pumpWidget(
          _app(SocialPlatform.facebookReels, offersReminder: true));
      await tester.pumpAndSettle();
      await _open(tester);
      expect(findDisplayText('โพสต์อัตโนมัติไม่ได้ แต่ PostDee เตือนให้โพสต์ได้'),
          findsNWidgets(2));
      await _tap(tester, _details);
      expect(
          findDisplayText(
              'ถึงเวลาโพสต์ PostDee จะแจ้งเตือน แล้วส่งคลิปกับแคปชั่นไปที่แอป Facebook ให้คุณกดโพสต์เอง'),
          findsNWidgets(2));
      expect(
          findDisplayText(
              'ถ้าอยากให้ PostDee โพสต์ให้ สร้างเพจได้ฟรี แล้วเชื่อมเพจแทน'),
          findsNothing);
      await _tap(tester, _close);

      // Instagram's personal row with reminders on, in English.
      await tester.pumpWidget(_app(SocialPlatform.instagramReels,
          offersReminder: true, locale: const Locale('en')));
      await tester.pumpAndSettle();
      await _open(tester);
      expect(
          findDisplayText(
              "Can't post automatically, but PostDee can remind you to post."),
          findsOneWidget);
      await _tap(tester, _details);
      expect(
          findDisplayText(
              'When it is time, PostDee reminds you and hands the clip and caption to the Instagram app, where you post it yourself.'),
          findsOneWidget);
    });

    testWidgets('closing the sheet on the switching steps connects nothing',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels));
      await _open(tester);
      await _tap(tester, _personal);
      await _tap(tester, _key('connect-account-type-close'));
      expect(_sheet, findsNothing);
      expect(_results(tester), [null]);
    });

    testWidgets('"where can I see my account type" opens the check at its question',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.instagramReels));
      await _open(tester);
      await _tap(tester, _where);
      expect(_key('instagram-pro-guide-ask'), findsOneWidget);
      expect(_key('instagram-pro-guide-steps'), findsNothing);

      await _tap(tester, _key('instagram-pro-guide-professional'));
      await _tap(tester, _key('instagram-pro-guide-connect'));
      expect(_sheet, findsNothing);
      expect(_results(tester), [ConnectAccountType.professional]);
    });

    testWidgets('account 2 or later says to use another Instagram account',
        (tester) async {
      await tester.pumpWidget(
          _app(SocialPlatform.instagramReels, anotherAccountSet: true));
      await _open(tester);
      expect(_otherAccountNote, findsOneWidget);
      expect(
          find.descendant(
              of: _otherAccountNote,
              matching: findDisplayText(_otherInstagramThai)),
          findsOneWidget);
      expect(
          tester
              .widget<Text>(find.descendant(
                  of: _otherAccountNote,
                  matching: findDisplayText(_otherInstagramThai)))
              .style
              ?.color,
          AppTheme.warning);
    });
  });

  group('Facebook', () {
    late UrlLauncherPlatform previousUrlLauncher;
    late _RecordingUrlLauncher urlLauncher;

    setUp(() {
      previousUrlLauncher = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = urlLauncher = _RecordingUrlLauncher();
    });

    tearDown(() => UrlLauncherPlatform.instance = previousUrlLauncher);

    testWidgets('asks where to post and lists Page, profile and group',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.facebookReels));
      await _open(tester);

      expect(findDisplayText('เชื่อมบัญชี Facebook Reels'), findsOneWidget);
      expect(findDisplayText('จะให้ PostDee โพสต์ลงที่ไหน'), findsOneWidget);
      expect(findDisplayText('เพจ'), findsOneWidget);
      expect(findDisplayText('สำหรับร้านค้า แบรนด์ และครีเอเตอร์'), findsOneWidget);
      expect(findDisplayText('โปรไฟล์ส่วนตัว'), findsOneWidget);
      expect(findDisplayText('หน้า Facebook ของตัวคุณเอง'), findsOneWidget);
      expect(findDisplayText('กลุ่ม'), findsOneWidget);
      expect(findDisplayText('กลุ่ม Facebook ที่คุณเป็นสมาชิกหรือผู้ดูแล'),
          findsOneWidget);
      expect(findDisplayText('โพสต์อัตโนมัติไม่ได้ ใช้เพจแทนได้'), findsNWidgets(2));
      expect(findDisplayText('ยังไม่มีเพจ สร้างเพจ Facebook'), findsOneWidget);
      // Nothing Instagram-only.
      expect(_professional, findsNothing);
      expect(_throughFacebook, findsNothing);
      expect(_forgotPassword, findsNothing);
      expect(_where, findsNothing);
      expect(_otherAccountNote, findsNothing);

      await _tap(tester, _details);
      for (final line in [
        'PostDee โพสต์และตั้งเวลาโพสต์ Reels ลงเพจให้อัตโนมัติ',
        'เข้าสู่ระบบด้วย Facebook ที่ดูแลเพจ แล้วเลือกเพจ',
        'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัว',
        'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงกลุ่ม',
      ]) {
        expect(findDisplayText(line), findsOneWidget, reason: line);
      }
    });

    testWidgets('Page goes on to the Facebook connection', (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.facebookReels));
      await _open(tester);
      await _tap(tester, _page);
      expect(_sheet, findsNothing);
      expect(_results(tester), [ConnectAccountType.page]);
    });

    for (final kind in ['profile', 'group']) {
      testWidgets('a $kind explains that PostDee posts only to Pages',
          (tester) async {
        await tester.pumpWidget(_app(SocialPlatform.facebookReels));
        await _open(tester);
        await _tap(tester, kind == 'profile' ? _profile : _group);

        expect(_picker, findsNothing);
        expect(_pageOnly, findsOneWidget);
        expect(findDisplayText('PostDee โพสต์ได้เฉพาะเพจ'), findsOneWidget);
        expect(
            findDisplayText(
                'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัวหรือกลุ่ม สร้างเพจได้ฟรี ใช้เวลาไม่กี่นาที แล้วกลับมาเชื่อมเพจที่นี่'),
            findsOneWidget);
        expect(findDisplayText('มีเพจแล้ว เชื่อมต่อเพจ'), findsOneWidget);
        expect(findDisplayText('สร้างเพจ Facebook'), findsOneWidget);
        expect(_results(tester), isEmpty);

        // Create opens Facebook's page and keeps the sheet.
        await _tap(tester, _pageOnlyCreate);
        expect(urlLauncher.launches, [facebookCreatePageUri.toString()]);
        expect(_pageOnly, findsOneWidget);

        // Back returns to the choice.
        await _tap(tester, _pageOnlyBack);
        expect(_pageOnly, findsNothing);
        expect(_picker, findsOneWidget);

        await _tap(tester, kind == 'profile' ? _profile : _group);
        await _tap(tester, _pageOnlyConnect);
        expect(_sheet, findsNothing);
        expect(_results(tester), [ConnectAccountType.page]);
      });
    }

    testWidgets('the create-page link opens Facebook and keeps the sheet',
        (tester) async {
      await tester.pumpWidget(_app(SocialPlatform.facebookReels));
      await _open(tester);
      await _tap(tester, _createPage);
      expect(urlLauncher.launches, [facebookCreatePageUri.toString()]);
      expect(_sheet, findsOneWidget);
      expect(_results(tester), isEmpty);
    });

    testWidgets('a create-page link that cannot open says so', (tester) async {
      urlLauncher.opens = false;
      await tester.pumpWidget(_app(SocialPlatform.facebookReels));
      await _open(tester);
      await _tap(tester, _createPage);
      expect(findDisplayText('เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง'),
          findsOneWidget);
      expect(_sheet, findsOneWidget);
    });

    testWidgets('account 2 or later says to choose another Page',
        (tester) async {
      await tester.pumpWidget(
          _app(SocialPlatform.facebookReels, anotherAccountSet: true));
      await _open(tester);
      expect(
          find.descendant(
              of: _otherAccountNote,
              matching: findDisplayText(_otherFacebookThai)),
          findsOneWidget);
    });

    testWidgets('reduced motion switches pages at once', (tester) async {
      await tester.pumpWidget(
          _app(SocialPlatform.facebookReels, reducedMotion: true));
      await _open(tester);
      await tester.tap(_profile);
      await tester.pump();
      await tester.pump();
      expect(_pageOnly, findsOneWidget);
      expect(_picker, findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('English', (tester) async {
    await tester.pumpWidget(_app(SocialPlatform.instagramReels,
        locale: const Locale('en'), offersFacebookLogin: true));
    await _open(tester);
    for (final text in [
      'Connect your Instagram Reels account',
      'What kind of Instagram account do you have?',
      'See what each option can do',
      'Professional',
      'Business or creator account',
      'Personal',
      "A regular account you haven't switched yet",
      "Can't connect yet. Switching to professional is free.",
      'Or connect another way',
      'Through Facebook',
      'For Instagram linked to a Facebook Page',
      'Forgot your Instagram password? Tap "Forgot password" on the sign-in page to set a new one.',
      'Where can I see my account type?',
    ]) {
      expect(findDisplayText(text), findsOneWidget, reason: text);
    }
    await _tap(tester, _details);
    expect(findDisplayText('Hide details'), findsOneWidget);
    expect(
        findDisplayText(
            'Sign in with your Instagram username and password, then allow PostDee'),
        findsOneWidget);
    await _tap(tester, _close);

    await tester.pumpWidget(
        _app(SocialPlatform.facebookReels, locale: const Locale('en')));
    await tester.pumpAndSettle();
    await _open(tester);
    for (final text in [
      'Connect your Facebook Reels account',
      'Where should PostDee post?',
      'Page',
      'For shops, brands and creators',
      'Personal profile',
      'Your own Facebook profile',
      'Group',
      'A Facebook group you belong to or manage',
      'No Page yet? Create a Facebook Page',
    ]) {
      expect(findDisplayText(text), findsOneWidget, reason: text);
    }
    expect(findDisplayText("Can't post automatically. Use a Page instead."),
        findsNWidgets(2));
    await _tap(tester, _group);
    for (final text in [
      'PostDee can post only to Pages',
      "Facebook doesn't let other apps post to personal profiles or groups. Creating a Page is free and takes a few minutes. Then come back and connect it here.",
      'I have a Page. Connect it',
      'Create a Facebook Page',
      'Back',
    ]) {
      expect(findDisplayText(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('Japanese uses its own words, not English', (tester) async {
    await tester.pumpWidget(_app(SocialPlatform.facebookReels,
        locale: const Locale('ja')));
    await _open(tester);
    expect(findDisplayText('PostDeeの投稿先はどこですか？'), findsOneWidget);
    expect(find.textContaining('Where should PostDee post'), findsNothing);
  });

  for (final mode in ThemeMode.values.where((m) => m != ThemeMode.system)) {
    testWidgets('both sheets draw with details in the ${mode.name} theme',
        (tester) async {
      for (final platform in [
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels
      ]) {
        await tester.pumpWidget(_app(platform,
            mode: mode, offersFacebookLogin: true, anotherAccountSet: true));
        await tester.pumpAndSettle();
        await _open(tester);
        await _tap(tester, _details);
        expect(tester.takeException(), isNull, reason: platform.name);
        if (platform == SocialPlatform.facebookReels) {
          await _tap(tester, _profile);
          expect(tester.takeException(), isNull);
        }
        await _tap(tester, _close);
      }
    });
  }

  for (final (width, scale) in [(393.0, 1.0), (360.0, 1.3)]) {
    testWidgets('Thai lines keep words whole and end evenly at $width dp, ${scale}x',
        (tester) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _loadAppFont(tester);

      await tester.pumpWidget(
          _app(SocialPlatform.instagramReels, offersFacebookLogin: true));
      await _open(tester);
      await _tap(tester, _details);
      expect(tester.takeException(), isNull);
      // No lone last word, measured against the column each text may use.
      final rowWidth = width - 2 * AppTheme.spaceLg;
      for (final text in [
        'บัญชี Instagram ของคุณเป็นแบบไหน',
        'จำรหัส Instagram ไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้าเข้าสู่ระบบเพื่อตั้งรหัสใหม่',
      ]) {
        expectNoShortLastLine(tester, findDisplayText(text), width: rowWidth);
      }
      for (final text in [
        'เปลี่ยนในแอป Instagram ประมาณ 1 นาที ผู้ติดตามและโพสต์เดิมอยู่ครบ',
        'เข้าสู่ระบบด้วย Facebook แล้วเลือกเพจที่ผูกกับ Instagram',
      ]) {
        final line = findDisplayText(text);
        final column = tester
            .getSize(find.ancestor(of: line, matching: find.byType(Column)).first)
            .width;
        expectNoShortLastLine(tester, line, width: column);
      }
      expectWordOnOneLine(
          tester, findDisplayText('บัญชีธุรกิจหรือครีเอเตอร์'), 'ครีเอเตอร์');
      expectWordOnOneLine(
          tester,
          findDisplayText(
              'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram แล้วกดอนุญาต'),
          'Instagram');
      expectWordOnOneLine(
          tester,
          findDisplayText(
              'จำรหัส Instagram ไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้าเข้าสู่ระบบเพื่อตั้งรหัสใหม่'),
          'ลืมรหัสผ่าน');
      // The 2026-12-16 render split "เข้าสู่ | ระบบ" at the end of a line.
      expectWordOnOneLine(
          tester,
          findDisplayText(
              'จำรหัส Instagram ไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้าเข้าสู่ระบบเพื่อตั้งรหัสใหม่'),
          'เข้าสู่ระบบ');
      await _tap(tester, _close);

      await tester.pumpWidget(_app(SocialPlatform.facebookReels));
      await tester.pumpAndSettle();
      await _open(tester);
      await _tap(tester, _group);
      expect(tester.takeException(), isNull);
      expectNoShortLastLine(
          tester,
          findDisplayText(
              'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัวหรือกลุ่ม สร้างเพจได้ฟรี ใช้เวลาไม่กี่นาที แล้วกลับมาเชื่อมเพจที่นี่'),
          width: rowWidth - 2 * AppTheme.spaceMd);
      expectWordOnOneLine(
          tester,
          findDisplayText(
              'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัวหรือกลุ่ม สร้างเพจได้ฟรี ใช้เวลาไม่กี่นาที แล้วกลับมาเชื่อมเพจที่นี่'),
          'โปรไฟล์');
    });
  }
}
