import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/instagram_pro_account_guide.dart';

import 'support/line_break_expectations.dart';

// Owner pick 2026-12-14 (option 3 of three samples): a seller whose
// Instagram connect fails cannot be told why (Instagram sends no reason), so
// the guide first asks whether their profile shows "แดชบอร์ดมืออาชีพ".
// Without it they see how to switch to a professional account, step by step
// with drawn screens; with it they see the other common causes.

Finder _key(String value) => find.byKey(ValueKey(value));

final _guide = _key('instagram-pro-guide');
final _ask = _key('instagram-pro-guide-ask');
final _steps = _key('instagram-pro-guide-steps');
final _tips = _key('instagram-pro-guide-tips');
final _personal = _key('instagram-pro-guide-personal');
final _professional = _key('instagram-pro-guide-professional');
final _connect = _key('instagram-pro-guide-connect');
final _back = _key('instagram-pro-guide-back');
final _close = _key('instagram-pro-guide-close');

class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final results = <bool>[];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: FilledButton(
            key: const ValueKey('open'),
            onPressed: () async {
              final connect = await showInstagramProAccountGuide(context);
              setState(() => results.add(connect));
            },
            child: const Text('open'),
          ),
        ),
      );
}

Widget _app({Locale locale = const Locale('th'), ThemeMode mode = ThemeMode.light}) {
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
    home: const _Host(),
  );
}

List<bool> _results(WidgetTester tester) =>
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

/// The Text inside [scope] whose words contain [snippet].
Finder _textIn(Finder scope, String snippet) => find.descendant(
    of: scope,
    matching: find.byWidgetPredicate((widget) =>
        widget is Text &&
        (widget.data ?? '').replaceAll('⁠', '').contains(snippet)));

void main() {
  testWidgets('asks first whether the profile shows the professional dashboard',
      (tester) async {
    await tester.pumpWidget(_app());
    await _open(tester);

    expect(_guide, findsOneWidget);
    expect(_ask, findsOneWidget);
    expect(findDisplayText('เช็กบัญชี Instagram'), findsOneWidget);
    expect(findDisplayText('บัญชี Instagram ของคุณมีปุ่มนี้ไหม'), findsOneWidget);
    expect(findDisplayText('เปิดหน้าโปรไฟล์ในแอป Instagram แล้วดูใต้ชื่อ'),
        findsOneWidget);
    // The drawn profile shows the button the seller looks for.
    expect(_key('instagram-pro-art-dashboard'), findsOneWidget);
    expect(findDisplayText('แดชบอร์ดมืออาชีพ'), findsOneWidget);
    expect(findDisplayText('ไม่มีปุ่มนี้'), findsOneWidget);
    expect(findDisplayText('ยังเป็นบัญชีส่วนตัว ดูวิธีเปลี่ยน'), findsOneWidget);
    expect(findDisplayText('มีปุ่มนี้'), findsOneWidget);
    expect(findDisplayText('เป็นบัญชีมืออาชีพแล้ว'), findsOneWidget);
    // Nothing to connect from the question itself.
    expect(_connect, findsNothing);
    expect(_back, findsNothing);
  });

  testWidgets('no dashboard: five drawn steps, then connect', (tester) async {
    await tester.pumpWidget(_app());
    await _open(tester);

    await _tap(tester, _personal);
    expect(_ask, findsNothing);
    expect(_steps, findsOneWidget);
    expect(findDisplayText('ต้องเปลี่ยนเป็นบัญชีมืออาชีพก่อน'), findsOneWidget);
    expect(
        findDisplayText(
            'ฟรี ใช้เวลาประมาณ 1 นาที ทำในแอป Instagram ผู้ติดตามและโพสต์เดิมอยู่ครบ'),
        findsOneWidget);
    const steps = [
      'เปิดแอป Instagram แล้วกดรูปโปรไฟล์ที่มุมขวาล่าง',
      'กดปุ่มเมนูสามขีดที่มุมขวาบน',
      'เลื่อนลงแล้วกด "ประเภทบัญชีและเครื่องมือ"',
      'กด "เปลี่ยนเป็นบัญชีมืออาชีพ"',
      'เลือกหมวดหมู่ แล้วเลือก "ธุรกิจ" หรือ "ครีเอเตอร์" จนเสร็จ',
    ];
    for (var i = 0; i < steps.length; i++) {
      final card = _key('instagram-pro-guide-step-${i + 1}');
      expect(card, findsOneWidget, reason: 'step ${i + 1}');
      expect(_textIn(card, 'ขั้นที่ ${i + 1} จาก 5'), findsOneWidget);
      expect(_textIn(card, steps[i]), findsOneWidget, reason: steps[i]);
    }
    // Every step marks what to tap on its drawing.
    expect(_key('instagram-pro-art-target'), findsNWidgets(steps.length));
    expect(findDisplayText('เลื่อนการ์ดไปทางซ้ายเพื่อดูขั้นต่อไป'), findsOneWidget);

    await _tap(tester, _connect);
    expect(_guide, findsNothing);
    expect(_results(tester), [true]);
  });

  testWidgets('dashboard shown: the other common causes, then connect',
      (tester) async {
    await tester.pumpWidget(_app());
    await _open(tester);

    await _tap(tester, _professional);
    expect(_tips, findsOneWidget);
    expect(findDisplayText('บัญชีพร้อมแล้ว ตอนเชื่อมต่อให้ทำแบบนี้'), findsOneWidget);
    for (final line in [
      'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram',
      'เป็นคนละรหัสกับ Facebook และอย่ากดปุ่ม Facebook เพราะหน้าอาจค้าง',
      'ไม่มีรหัส Instagram หรือจำไม่ได้',
      'ถ้าเคยสมัครด้วย Facebook อาจยังไม่มีรหัส ให้กด "ลืมรหัสผ่าน" ในหน้านั้น ตั้งรหัสใหม่ แล้วเชื่อมต่ออีกครั้ง',
      'มีหลายบัญชี',
      'เลือกบัญชีที่เป็นมืออาชีพ ถ้าหน้าขึ้นบัญชีอื่น ให้กดเปลี่ยนบัญชีในหน้านั้น',
    ]) {
      expect(findDisplayText(line), findsOneWidget, reason: line);
    }
    expect(findDisplayText('เชื่อมต่อ Instagram'), findsOneWidget);

    await _tap(tester, _connect);
    expect(_results(tester), [true]);
  });

  testWidgets('back returns to the question; closing connects nothing',
      (tester) async {
    await tester.pumpWidget(_app());
    await _open(tester);

    await _tap(tester, _personal);
    await _tap(tester, _back);
    expect(_ask, findsOneWidget);
    expect(_steps, findsNothing);

    await _tap(tester, _professional);
    await _tap(tester, _back);
    expect(_ask, findsOneWidget);

    await _tap(tester, _close);
    expect(_guide, findsNothing);
    expect(_results(tester), [false]);
  });

  testWidgets('English', (tester) async {
    await tester.pumpWidget(_app(locale: const Locale('en')));
    await _open(tester);

    expect(findDisplayText('Check your Instagram account'), findsOneWidget);
    expect(findDisplayText('Does your Instagram profile have this button?'),
        findsOneWidget);
    expect(findDisplayText('Professional dashboard'), findsOneWidget);

    await _tap(tester, _personal);
    expect(
        _textIn(_key('instagram-pro-guide-step-3'),
            'Scroll down and tap "Account type and tools".'),
        findsOneWidget);
    expect(_textIn(_key('instagram-pro-guide-step-3'), 'Step 3 of 5'),
        findsOneWidget);
    expect(findDisplayText("I've switched. Connect Instagram"), findsOneWidget);
  });

  testWidgets('Japanese uses its own words, not English', (tester) async {
    await tester.pumpWidget(_app(locale: const Locale('ja')));
    await _open(tester);

    expect(find.textContaining('Check your Instagram account'), findsNothing);
    expect(find.textContaining('Professional dashboard'), findsNothing);
    await _tap(tester, _personal);
    expect(find.textContaining('Account type and tools'), findsNothing);
    expect(find.textContaining('Switch to a professional account first'),
        findsNothing);
  });

  testWidgets('dark mode draws the same pages', (tester) async {
    await tester.pumpWidget(_app(mode: ThemeMode.dark));
    addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
    await _open(tester);
    expect(_key('instagram-pro-art-dashboard'), findsOneWidget);
    await _tap(tester, _personal);
    expect(_key('instagram-pro-art-target'), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  for (final (width, scale) in [(393.0, 1.0), (360.0, 1.3), (320.0, 2.0)]) {
    testWidgets(
        'fits and keeps words whole at $width dp, ${scale}x text',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _loadAppFont(tester);
      await tester.pumpWidget(_app());
      await _open(tester);
      expect(tester.takeException(), isNull);

      if (scale < 2) {
        expectWordOnOneLine(
            tester, _textIn(_ask, 'ยังเป็นบัญชีส่วนตัว'), 'ส่วนตัว');
        expectWordOnOneLine(
            tester, _textIn(_ask, 'เป็นบัญชีมืออาชีพแล้ว'), 'มืออาชีพ');
      }

      await _tap(tester, _personal);
      expect(tester.takeException(), isNull);
      if (scale < 2) {
        for (final (step, word) in [
          (1, 'มุมขวาล่าง'),
          (3, 'เครื่องมือ'),
          (4, 'มืออาชีพ'),
          (5, 'ครีเอเตอร์'),
        ]) {
          final card = _key('instagram-pro-guide-step-$step');
          await tester.ensureVisible(card);
          await tester.pumpAndSettle();
          expectWordOnOneLine(tester, _textIn(card, word), word);
        }
        expectWordOnOneLine(tester,
            _textIn(_steps, 'ผู้ติดตามและโพสต์'), 'ผู้ติดตาม');
      }

      await _tap(tester, _back);
      await _tap(tester, _professional);
      expect(tester.takeException(), isNull);
      if (scale < 2) {
        expectWordOnOneLine(
            tester, _textIn(_tips, 'ชื่อผู้ใช้และรหัสผ่าน'), 'รหัสผ่าน');
        expectWordOnOneLine(
            tester, _textIn(_tips, 'ตั้งรหัสใหม่'), 'ลืมรหัสผ่าน');
      }
    });
  }
}
