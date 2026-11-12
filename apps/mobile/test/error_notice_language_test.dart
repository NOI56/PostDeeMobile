import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';

void main() {
  test('shared API copy translates both ways, leaving unrelated text alone',
      () {
    const pairs = {
      apiUnavailableMessage:
          'PostDee is temporarily unavailable. Please try again later.',
      apiTimeoutMessage: 'The request took too long. Please try again.',
      'เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่':
          'Cannot connect to PostDee. Check your internet connection and try again.',
      'กรุณาเข้าสู่ระบบใหม่ แล้วลองอีกครั้ง': 'Please sign in again and retry.',
      'มีคำขอมากเกินไป กรุณารอสักครู่แล้วลองใหม่':
          'Too many requests. Wait a moment and try again.',
      'ดำเนินการไม่สำเร็จ กรุณาลองใหม่อีกครั้ง':
          'Could not complete the action. Please try again.',
      postCreditShortageMessage: postCreditShortageEnglishMessage,
    };
    for (final entry in pairs.entries) {
      expect(localizeApiErrorMessage(entry.key, 'en'), entry.value);
      expect(localizeApiErrorMessage(entry.value, 'th'), entry.key);
    }
    expect(localizeApiErrorMessage('My caption ภาษาไทย', 'en'),
        'My caption ภาษาไทย');
  });

  test('notice guard replaces the wrong script only at notice boundaries', () {
    const thai = 'ดำเนินการไม่สำเร็จ กรุณาลองใหม่';
    const english = 'Please try again.';
    expect(ensureNoticeLanguage('Error ภาษาไทย', 'en', thai, english), english);
    expect(
        ensureNoticeLanguage('PlatformException(secret)', 'th', thai, english),
        thai);
    expect(ensureNoticeLanguage('เชื่อมต่อ TikTok ใหม่', 'th', thai, english),
        'เชื่อมต่อ TikTok ใหม่');
    expect(ensureNoticeLanguage('Reconnect TikTok.', 'en', thai, english),
        'Reconnect TikTok.');
  });

  test('API error language is a required argument', () {
    final source =
        File('lib/core/network/api_error_message.dart').readAsStringSync();
    expect(source, contains('required String languageCode'));
    expect(source, isNot(contains("String languageCode = 'th'")));
  });

  test('customer error assignments never interpolate caught exceptions', () {
    final unsafe = RegExp(
      r'''(?:_\w*[Ee]rror\w*\s*=\s*|SnackBar\s*\(\s*content:\s*(?:Text|CaptionText|LinkInBioText)\s*\(\s*)(?:['"][^'"\r\n]*['"]\s*)*['"][^'"\r\n]*\$(?:error\b|\{error(?:\.[^}]*)?\})''',
    );
    expect(unsafe.hasMatch(r"_errorMessage = 'เลือกวิดีโอไม่ได้: $error'"),
        isTrue);
    expect(unsafe.hasMatch(r"_errorMessage = '$count รายการ'"), isFalse);
    expect(
        unsafe.hasMatch(
            r"SnackBar(content: CaptionText('Failed: ${error.message}'))"),
        isTrue);
    expect(unsafe.hasMatch("_errorMessage = 'Failed: '\n" r"'$error'"), isTrue);
    final failures = <String>[];
    for (final file in Directory('lib/features')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))) {
      // Retired editor compatibility code is outside this task's notice flows.
      if (file.path.replaceAll('\\', '/').contains('/ai_editing/')) continue;
      if (unsafe.hasMatch(file.readAsStringSync())) failures.add(file.path);
    }
    expect(failures, isEmpty,
        reason:
            'Use app-owned copy; keep caught exception details out of notices.');
  });
}
