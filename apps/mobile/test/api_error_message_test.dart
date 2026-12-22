import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

void main() {
  test('gateway errors use Thai service recovery copy without exposing HTML',
      () {
    expect(
        apiErrorMessage(const ApiException('<html>Service Suspended</html>',
            statusCode: 503), languageCode: 'th'),
        apiUnavailableMessage);
  });
  test('typed and transport deadlines share the Thai timeout message', () {
    expect(
        apiErrorMessage(const ApiException('internal timeout',
            code: apiRequestTimeoutCode, statusCode: 408), languageCode: 'th'),
        apiTimeoutMessage);
    expect(
        apiErrorMessage(TimeoutException('internal host'), languageCode: 'th'), apiTimeoutMessage);
  });
  test('network errors do not expose hosts or technical exception types', () {
    expect(apiErrorMessage(const SocketException('secret-host'), languageCode: 'th'),
        'เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่');
  });
  test(
      'Thai validation remains actionable and unknown technical errors use the screen fallback',
      () {
    expect(
        apiErrorMessage(
            const ApiException('เลือกเวลาในอนาคต', statusCode: 400), languageCode: 'th'),
        'เลือกเวลาในอนาคต');
    expect(
        apiErrorMessage(const ApiException('Request failed'),
            languageCode: 'th',
            fallbackMessage: 'โหลดข้อมูลไม่สำเร็จ'),
        'โหลดข้อมูลไม่สำเร็จ');
  });

  test('post credit shortage names credits instead of the connection', () {
    const error = ApiException(
        'Starter included monthly post units and available purchased credits are exhausted',
        statusCode: 402,
        code: 'POST_LIMIT_REACHED');
    expect(
        apiErrorMessage(error,
            languageCode: 'th',
            fallbackMessage:
                'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่'),
        postCreditShortageMessage);
    expect(apiErrorMessage(error, languageCode: 'en'),
        postCreditShortageEnglishMessage);
    expect(postCreditShortageMessage, isNot(contains('เชื่อมต่อ')));
  });

  // Release review 2026-12-10: Business is the top plan and credit packs
  // are not sold, so its shortage says to wait for next month instead.
  test('a Business post credit shortage never says to upgrade', () {
    const error = ApiException(
        'Business included monthly post units are exhausted',
        statusCode: 402,
        code: 'POST_LIMIT_REACHED');
    expect(apiErrorMessage(error, languageCode: 'th', business: true),
        postCreditShortageBusinessMessage);
    expect(apiErrorMessage(error, languageCode: 'en', business: true),
        postCreditShortageBusinessEnglishMessage);
    // Other plans keep the upgrade advice.
    expect(apiErrorMessage(error, languageCode: 'th'),
        postCreditShortageMessage);
    expect(postCreditShortageMessageFor(business: true),
        postCreditShortageBusinessMessage);
    expect(postCreditShortageMessageFor(business: false),
        postCreditShortageMessage);
    expect(postCreditShortageBusinessMessage, isNot(contains('อัปเกรด')));
    expect(postCreditShortageBusinessEnglishMessage,
        isNot(contains('upgrade')));
    expect(localizeApiErrorMessage(postCreditShortageBusinessMessage, 'en'),
        postCreditShortageBusinessEnglishMessage);
    expect(
        localizeApiErrorMessage(postCreditShortageBusinessEnglishMessage, 'th'),
        postCreditShortageBusinessMessage);
    for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
      final shown =
          localizeApiErrorMessage(postCreditShortageBusinessMessage, language);
      expect(shown, isNot(postCreditShortageBusinessEnglishMessage),
          reason: language);
      expect(shown, isNot(postCreditShortageBusinessMessage), reason: language);
    }
  });

  test('a deleted upload file asks for the clip to be uploaded again', () {
    const error = ApiException(
        'The uploaded clip file expired and was deleted. Upload the clip again.',
        statusCode: 409,
        code: 'UPLOAD_MEDIA_EXPIRED');
    expect(
        apiErrorMessage(error,
            languageCode: 'th',
            fallbackMessage:
                'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่'),
        uploadMediaExpiredMessage);
    expect(apiErrorMessage(error, languageCode: 'en'),
        uploadMediaExpiredEnglishMessage);
    expect(localizeApiErrorMessage(uploadMediaExpiredMessage, 'en'),
        uploadMediaExpiredEnglishMessage);
    // One message for every deleted upload, a finished post's file or an
    // upload no post used: nothing was charged and sending again uploads.
    expect(uploadMediaExpiredMessage, contains('ไม่ใช้เครดิต'));
    expect(uploadMediaExpiredMessage, contains('กดส่งอีกครั้ง'));
    expect(uploadMediaExpiredMessage, isNot(contains('เชื่อมต่อ')));
    // Every other interface language has its own copy, not the English.
    const translated = {
      'vi': 'Tệp video đã tải lên đã hết hạn và bị xóa. Bài đăng này chưa được gửi và không dùng lượt đăng nào. Hãy gửi lại, video sẽ được tải lên lại.',
      'tl': 'Nag-expire at binura na ang na-upload na file ng clip. Hindi naipadala ang post na ito at walang nagamit na post credit. Ipadala muli at ia-upload ulit ang clip.',
      'ja': 'アップロード済みのクリップファイルは期限切れのため削除されました。この投稿は送信されておらず、投稿クレジットも使われていません。もう一度送信すると、クリップをアップロードし直します。',
    };
    for (final MapEntry(key: language, value: copy) in translated.entries) {
      expect(apiErrorMessage(error, languageCode: language), copy,
          reason: language);
      expect(localizeApiErrorMessage(uploadMediaExpiredMessage, language),
          copy,
          reason: language);
    }
  });

  test('an unverified app copy asks for the store version, not a new sign-in',
      () {
    const error = ApiException('App could not be verified',
        statusCode: 403, code: 'APP_NOT_VERIFIED');
    const thai =
        'ยืนยันแอป PostDee นี้ไม่ได้ กรุณาติดตั้งจาก Google Play หรือ App Store';
    const english =
        "This copy of PostDee can't be verified. Install it from Google Play or the App Store.";

    expect(appNotVerifiedCode, 'APP_NOT_VERIFIED');
    expect(
        apiErrorMessage(error,
            languageCode: 'th', fallbackMessage: 'โหลดข้อมูลไม่สำเร็จ'),
        thai);
    expect(
        apiErrorMessage(error,
            languageCode: 'en',
            fallbackMessage: 'Could not load your plan. Please try again.'),
        english);
    expect(appNotVerifiedMessage, thai);
    expect(appNotVerifiedEnglishMessage, english);
    expect(localizeApiErrorMessage(thai, 'en'), english);
    expect(localizeApiErrorMessage(english, 'th'), thai);
    expect(apiErrorMessage(error, languageCode: 'vi'),
        'Không thể xác minh bản PostDee này. Hãy cài đặt từ Google Play hoặc App Store.');
    expect(apiErrorMessage(error, languageCode: 'tl'),
        'Hindi ma-verify ang kopyang ito ng PostDee. I-install ito mula sa Google Play o sa App Store.');

    for (final language in ['th', 'en', 'vi', 'tl']) {
      final message = apiErrorMessage(error, languageCode: language);
      expect(message, isNot(contains('Firebase')));
      expect(message, isNot(contains('Integrity')));
      expect(message, isNot(contains('App Check')));
      expect(message, isNot(contains('เข้าสู่ระบบ')));
      expect(message.toLowerCase(), isNot(contains('sign in')));
    }
  });

  test('a 403 without the verification code keeps the screen fallback', () {
    expect(
      apiErrorMessage(const ApiException('Forbidden', statusCode: 403),
          languageCode: 'en',
          fallbackMessage: 'Could not load your plan. Please try again.'),
      'Could not load your plan. Please try again.',
    );
  });

  test('English gateway and deadline copy hides provider details', () {
    expect(
      apiErrorMessage(
        const ApiException('<html>private provider failure</html>',
            statusCode: 503),
        languageCode: 'en',
      ),
      'PostDee is temporarily unavailable. Please try again later.',
    );
    for (final error in [
      TimeoutException('private host'),
      const ApiException('internal timeout', code: apiRequestTimeoutCode),
      const ApiException('upstream response', statusCode: 408),
    ]) {
      expect(
        apiErrorMessage(error, languageCode: 'en'),
        'The request took too long. Please try again.',
      );
    }
  });

  test('English transport errors do not expose host or certificate details',
      () {
    for (final error in [
      const SocketException('private host'),
      const HttpException('private upstream URL'),
      const HandshakeException('private certificate'),
    ]) {
      expect(
        apiErrorMessage(error, languageCode: 'en'),
        'Cannot connect to PostDee. Check your internet connection and try again.',
      );
    }
  });

  test('English authentication and rate limits provide recovery actions', () {
    expect(
      apiErrorMessage(const ApiException('private', statusCode: 401),
          languageCode: 'en'),
      'Please sign in again and retry.',
    );
    expect(
      apiErrorMessage(const ApiException('private', statusCode: 429),
          languageCode: 'en'),
      'Too many tries in a short time. Wait a moment and try again.',
    );
  });

  test('English uses the screen fallback for validation and technical errors',
      () {
    for (final error in [
      const ApiException('เลือกเวลาในอนาคต', statusCode: 400),
      const ApiException('<html>upstream failure</html>'),
      const ApiException('Exception: private provider details'),
      const ApiException('Request failed'),
      StateError('private state'),
    ]) {
      expect(
        apiErrorMessage(error,
            languageCode: 'en',
            fallbackMessage: 'Could not load your plan. Please try again.'),
        'Could not load your plan. Please try again.',
      );
    }
  });

  test('English has a safe default fallback when no screen copy is supplied',
      () {
    expect(
      apiErrorMessage(const ApiException('เลือกเวลาในอนาคต', statusCode: 400),
          languageCode: 'en'),
      'Could not complete the action. Please try again.',
    );
    expect(
      apiErrorMessage(StateError('private state'), languageCode: 'en'),
      'Could not complete the action. Please try again.',
    );
  });
}
