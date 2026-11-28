import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/auth/auth_controller.dart';
import 'package:postdee_mobile/features/auth/phone_code_boxes.dart';
import 'package:postdee_mobile/features/auth/phone_verification_screen.dart';
import 'package:postdee_mobile/features/auth/phone_verification_service.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/shared/postdee_spring_motion.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('phone-code-capture');
const _session = AuthSession(userId: 'account-a', idToken: 'token-a');
const _wrongCode = 'รหัส OTP ไม่ถูกต้อง กรุณากรอกรหัสล่าสุดจาก SMS อีกครั้ง';

final _field = find.byKey(const ValueKey('phone-verification-code-field'));
final _confirm = find.byKey(const ValueKey('phone-verification-confirm-code'));
final _resend = find.byKey(const ValueKey('phone-verification-resend-code'));
final _shake = find.byKey(const ValueKey('phone-code-shake'));
final _errorFade = find.byKey(const ValueKey('phone-code-error-fade'));
Finder _box(int index) => find.byKey(ValueKey('phone-code-box-$index'));

String? _digit(WidgetTester tester, int index) {
  final text = find.descendant(of: _box(index), matching: find.byType(Text));
  return text.evaluate().isEmpty ? null : tester.widget<Text>(text).data;
}

List<String?> _digits(WidgetTester tester) =>
    [for (var i = 0; i < phoneCodeLength; i++) _digit(tester, i)];

BorderSide _edge(WidgetTester tester, int index) {
  final box = tester.widget<DecoratedBox>(
      find.descendant(of: _box(index), matching: find.byType(DecoratedBox)));
  return ((box.decoration as BoxDecoration).border! as Border).top;
}

double _shakeX(WidgetTester tester) =>
    tester.widget<Transform>(_shake).transform.getTranslation().x;

/// Scale of the digit in box [index]; 1 when it is not popping.
double _digitScale(WidgetTester tester, int index) {
  final transform =
      find.descendant(of: _box(index), matching: find.byType(Transform));
  return transform.evaluate().isEmpty
      ? 1
      : tester.widget<Transform>(transform.first).transform.entry(0, 0);
}

double _errorOpacity(WidgetTester tester) =>
    tester.widget<PostDeeFade>(_errorFade).opacity;

Widget _app({
  PhoneVerificationCodeSender? send,
  PhoneVerificationCodeConfirmer? confirm,
  bool reduceMotion = false,
  bool dark = false,
  double scale = 1,
}) =>
    RepaintBoundary(
      key: _captureKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: PhoneVerificationScreen(
          sessionStore: PostDeeAuthSessionStore(initialSession: _session),
          sendCode: send ??
              (_) async => const PhoneVerificationStartResult.codeSent(
                  verificationId: 'verification-a'),
          confirmCode: confirm ??
              ({required verificationId, required smsCode}) async =>
                  throw const AuthUnavailableException(_wrongCode),
        ),
      ),
    );

Future<void> _toCodeStep(WidgetTester tester) async {
  await tester.enterText(
      find.byKey(const ValueKey('phone-verification-phone-field')),
      '+66812345678');
  final send = find.byKey(const ValueKey('phone-verification-send-code'));
  await tester.ensureVisible(send);
  await tester.pumpAndSettle();
  await tester.tap(send);
  await tester.pumpAndSettle();
  expect(_field, findsOneWidget);
}

/// Taps confirm and pumps until the refusal is on screen, without letting
/// time pass, so the shake is at its first frame.
Future<void> _refuse(WidgetTester tester) async {
  await tester.ensureVisible(_confirm);
  await tester.tap(_confirm);
  await tester.pump();
  await tester.pump();
  expect(_errorFade, findsOneWidget);
}

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void _phoneView(WidgetTester tester, {double height = 800}) {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() {
    final previous = AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
    AppTheme.applyThemeMode(ThemeMode.light);
    addTearDown(() => AppTheme.applyThemeMode(previous));
  });

  testWidgets('typing fills the boxes in order and pops only the new digit',
      (tester) async {
    await tester.pumpWidget(_app());
    await _toCodeStep(tester);
    expect(_digits(tester), List<String?>.filled(6, null));
    expect(find.byType(PostDeeSpringPop), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.enterText(_field, '4');
    await tester.pump();
    expect(_digits(tester), ['4', null, null, null, null, null]);
    expect(_digitScale(tester, 0), lessThan(1));
    // The box for the next digit takes the accent while the field has focus.
    expect(_edge(tester, 1).color, AppTheme.accentCyanInk);
    expect(_edge(tester, 2).color, AppTheme.border);
    await tester.pumpAndSettle();

    await tester.enterText(_field, '48');
    await tester.pump();
    await tester.enterText(_field, '481');
    await tester.pump();
    expect(_digits(tester), ['4', '8', '1', null, null, null]);
    expect(_digitScale(tester, 2), lessThan(1));
    // Digits already shown keep their settled pop and do not replay it.
    expect(find.byKey(const ValueKey('phone-code-pop-0-1')), findsOneWidget);
    expect(_digitScale(tester, 0), 1);
    expect(_edge(tester, 3).color, AppTheme.accentCyanInk);
    await tester.pumpAndSettle();
    expect(_digitScale(tester, 2), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // Deleting a digit pops nothing and empties its box.
    await tester.enterText(_field, '48');
    await tester.pump();
    expect(_digits(tester), ['4', '8', null, null, null, null]);
    expect(_digitScale(tester, 0), 1);
    expect(_digitScale(tester, 1), 1);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    for (var i = 0; i < phoneCodeLength; i++) {
      expect(_edge(tester, i).color, AppTheme.border);
    }
  });

  testWidgets('enterText on the old key and a pasted code still work',
      (tester) async {
    final codes = <String>[];
    await tester.pumpWidget(_app(
      confirm: ({required verificationId, required smsCode}) async {
        codes.add(smsCode);
        return _session;
      },
    ));
    await _toCodeStep(tester);
    // A whole code at once (a paste or autofill) fills every box together.
    await tester.enterText(_field, 'ab12.34x567890');
    await tester.pump();
    final field = tester.widget<TextField>(_field);
    expect(field.controller!.text, '123456');
    expect(field.maxLength, 6);
    expect(field.keyboardType, TextInputType.number);
    expect(field.decoration!.hintText, '123456');
    expect(_digits(tester), ['1', '2', '3', '4', '5', '6']);
    final first = _digitScale(tester, 0);
    expect(first, lessThan(1));
    for (var i = 1; i < phoneCodeLength; i++) {
      expect(_digitScale(tester, i), first, reason: 'box $i pops in step');
    }
    await tester.pumpAndSettle();
    // The full code leaves no accent box.
    for (var i = 0; i < phoneCodeLength; i++) {
      expect(_edge(tester, i).color, AppTheme.border);
    }

    await tester.ensureVisible(_confirm);
    await tester.tap(_confirm);
    await tester.pump();
    await tester.pump();
    // Nothing stands between a correct code and the done step.
    expect(find.text('ยืนยันเบอร์เรียบร้อย'), findsOneWidget);
    expect(codes, ['123456']);
  });

  testWidgets('tapping the boxes focuses the field with the caret at the end',
      (tester) async {
    await tester.pumpWidget(_app());
    await _toCodeStep(tester);
    await tester.enterText(_field, '12');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final controller = tester.widget<TextField>(_field).controller!;
    controller.selection = const TextSelection.collapsed(offset: 0);

    await tester.tapAt(tester.getCenter(_box(0)));
    await tester.pumpAndSettle();
    final editable =
        find.descendant(of: _field, matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
    expect(controller.selection, const TextSelection.collapsed(offset: 2));
    expect(_edge(tester, 2).color, AppTheme.accentCyanInk);
  });

  testWidgets('a refused code shakes once and marks the boxes until edited',
      (tester) async {
    await tester.pumpWidget(_app());
    await _toCodeStep(tester);
    await tester.enterText(_field, '481502');
    await tester.pumpAndSettle();
    expect(_shakeX(tester), 0);

    await _refuse(tester);
    expect(find.text(_wrongCode), findsOneWidget);
    for (var i = 0; i < phoneCodeLength; i++) {
      expect(_edge(tester, i).color, AppTheme.danger);
    }
    await tester.pump(const Duration(milliseconds: 76));
    expect(_shakeX(tester), lessThan(-3));
    await tester.pump(const Duration(milliseconds: 76));
    expect(_shakeX(tester), greaterThan(3));
    await tester.pump(PostDeeMotion.inputShake);
    expect(_shakeX(tester), 0);
    // It settles (the tap's ink and the fade finish too) and stays still.
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_shakeX(tester), 0);
    // The mark stays while the refused code is unchanged.
    expect(_edge(tester, 0).color, AppTheme.danger);

    // A second refusal of the same code shakes once more.
    await _refuse(tester);
    await tester.pump(const Duration(milliseconds: 76));
    expect(_shakeX(tester), lessThan(-3));
    await tester.pumpAndSettle();
    expect(_shakeX(tester), 0);

    await tester.enterText(_field, '48150');
    await tester.pump();
    for (var i = 0; i < phoneCodeLength; i++) {
      expect(_edge(tester, i).color, isNot(AppTheme.danger));
    }
    // The error text itself stays until the next attempt, as before.
    expect(find.text(_wrongCode), findsOneWidget);
    await tester.pumpAndSettle();
    expect(_shakeX(tester), 0);
  });

  testWidgets('an SMS resend error neither shakes nor marks the boxes',
      (tester) async {
    var sends = 0;
    await tester.pumpWidget(_app(send: (_) async {
      sends += 1;
      if (sends > 1) throw StateError('network');
      return const PhoneVerificationStartResult.codeSent(
          verificationId: 'verification-a');
    }));
    await _toCodeStep(tester);
    // First build of the code step plays nothing.
    expect(_shakeX(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    await tester.ensureVisible(_resend);
    await tester.tap(_resend);
    await tester.pump();
    await tester.pump();
    expect(find.text('ส่งรหัส OTP ไม่สำเร็จ'), findsOneWidget);
    for (final step in [0, 76, 76, 300]) {
      await tester.pump(Duration(milliseconds: step));
      expect(_shakeX(tester), 0);
      expect(_edge(tester, 0).color, isNot(AppTheme.danger));
    }
    // The error still fades in.
    await tester.pumpAndSettle();
    expect(_errorOpacity(tester), 1);
  });

  testWidgets('a one-line error fades in without moving the confirm button',
      (tester) async {
    _phoneView(tester);
    await tester.pumpWidget(_app(
      confirm: ({required verificationId, required smsCode}) async =>
          throw StateError('offline'),
    ));
    await _toCodeStep(tester);
    await tester.enterText(_field, '123456');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final before = tester.getRect(_confirm);
    final resendBefore = tester.getRect(_resend);

    await _refuse(tester);
    expect(find.text('ยืนยันรหัสไม่สำเร็จ'), findsOneWidget);
    expect(_errorOpacity(tester), lessThan(1));
    await tester.pump(PostDeeMotion.stateChange ~/ 2);
    expect(_errorOpacity(tester), greaterThan(0));
    expect(_errorOpacity(tester), lessThan(1));
    await tester.pumpAndSettle();
    expect(_errorOpacity(tester), 1);
    expect(tester.getRect(_confirm), before);
    expect(tester.getRect(_resend), resendBefore);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('360 dp at text scale 2.0 shrinks digits instead of clipping',
      (tester) async {
    _phoneView(tester);
    await tester.pumpWidget(_app(scale: 2));
    await _toCodeStep(tester);
    await tester.enterText(_field, '888888');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (var i = 0; i < phoneCodeLength; i++) {
      final box = tester.getRect(_box(i));
      expect(box.height, greaterThanOrEqualTo(48));
      final digit = tester.getRect(
          find.descendant(of: _box(i), matching: find.byType(RichText)));
      expect(box.contains(digit.topLeft), isTrue, reason: 'box $i');
      expect(box.contains(digit.bottomRight - const Offset(.01, .01)), isTrue,
          reason: 'box $i');
    }
    expect(tester.getRect(_box(5)).right,
        lessThanOrEqualTo(360 - AppTheme.spaceLg));
    await _refuse(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion shows no shake, no pop and no fade',
      (tester) async {
    await tester.pumpWidget(_app(reduceMotion: true));
    await _toCodeStep(tester);
    await tester.enterText(_field, '4');
    await tester.pump();
    expect(_digits(tester).first, '4');
    expect(_digitScale(tester, 0), 1);
    await tester.enterText(_field, '481502');
    await tester.pump();
    for (var i = 0; i < phoneCodeLength; i++) {
      expect(_digitScale(tester, i), 1);
    }
    await tester.pumpAndSettle();

    await _refuse(tester);
    expect(_shakeX(tester), 0);
    expect(_errorOpacity(tester), 1);
    expect(_edge(tester, 0).color, AppTheme.danger);
    await tester.pump(const Duration(milliseconds: 76));
    expect(_shakeX(tester), 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('screen readers get one labelled field and no boxes',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    await _toCodeStep(tester);
    await tester.enterText(_field, '481');
    await tester.pumpAndSettle();
    // One text field: its label still ends with the field label, as before
    // (the card's heading merges into it just like it did), and its value
    // is the whole typed code.
    final node = tester.getSemantics(_field);
    expect(node, isSemantics(isTextField: true, value: '481'));
    expect(node.label, endsWith('รหัส OTP'));
    expect(find.bySemanticsLabel(RegExp(r'รหัส OTP$')), findsOneWidget);
    for (final digit in ['4', '8', '1']) {
      expect(find.bySemanticsLabel(digit), findsNothing);
    }
    semantics.dispose();
  });

  testWidgets('the boxes alone: digits present on build never pop',
      (tester) async {
    final controller = TextEditingController(text: '12');
    addTearDown(controller.dispose);
    Widget boxes(int refusals) => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: PhoneCodeBoxes(
              controller: controller,
              fieldKey: const ValueKey('phone-verification-code-field'),
              label: const Text('รหัส OTP'),
              hintText: '123456',
              refusals: refusals,
            ),
          ),
        );
    // Built after an earlier refusal: nothing shakes or turns red.
    await tester.pumpWidget(boxes(2));
    expect(_digits(tester), ['1', '2', null, null, null, null]);
    expect(find.byType(PostDeeSpringPop), findsNothing);
    expect(_edge(tester, 0).color, AppTheme.border);
    await tester.pump(const Duration(milliseconds: 76));
    expect(_shakeX(tester), 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    // A rebuild with the same count plays nothing either.
    await tester.pumpWidget(boxes(2));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_shakeX(tester), 0);
    await tester.pumpWidget(boxes(3));
    expect(_edge(tester, 0).color, AppTheme.danger);
    await tester.pump(const Duration(milliseconds: 76));
    expect(_shakeX(tester), isNot(0));
    await tester.pumpAndSettle();
  });

  for (final dark in [false, true]) {
    testWidgets('captures the code step ${dark ? 'dark' : 'light'}',
        (tester) async {
      _phoneView(tester, height: 640);
      AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
      await _fonts(tester);
      await tester.pumpWidget(_app(dark: dark));
      await _toCodeStep(tester);
      final prefix = dark ? 'dark' : 'light';
      await tester.tapAt(tester.getCenter(_box(0)));
      await tester.pumpAndSettle();
      if (!dark) await _capture(tester, '$prefix-1-empty');
      await tester.enterText(_field, '481');
      await tester.pumpAndSettle();
      await _capture(tester, '$prefix-2-three-digits');
      await tester.enterText(_field, '481502');
      await tester.pumpAndSettle();
      await _refuse(tester);
      await tester.pump(const Duration(milliseconds: 76));
      if (!dark) await _capture(tester, '$prefix-3-refused-mid-shake');
      await tester.pumpAndSettle();
      await _capture(tester, '$prefix-4-refused-settled');
    });
  }
}
