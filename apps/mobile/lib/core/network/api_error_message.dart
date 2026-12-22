import 'dart:async';
import 'dart:io';

import '../localization/postdee_text.dart';
import 'postdee_api_client.dart';

const apiUnavailableMessage =
    'ระบบ PostDee ไม่พร้อมใช้งานชั่วคราว กรุณาลองใหม่ภายหลัง';
const apiTimeoutMessage = 'ระบบตอบกลับช้าเกินไป กรุณาลองใหม่อีกครั้ง';
const networkUnavailableMessage =
    'เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่';

/// Whether [error] is a connection that could not be made or was dropped on
/// the way: no answer came, and the internet is what to check.
bool isConnectionFailure(Object error) =>
    error is SocketException ||
    error is HttpException ||
    error is HandshakeException;

/// Whether the request behind [error] may have reached PostDee although no
/// answer came back, so what it asked for may already have happened.
bool isRequestResultUnknown(Object error) =>
    isConnectionFailure(error) ||
    error is TimeoutException ||
    (error is ApiException &&
        (error.code == apiRequestTimeoutCode || error.statusCode == 408));

/// The API answers `402 POST_LIMIT_REACHED` when the selected channels need
/// more post credits than the account has. Name the credits so a seller does
/// not retry the upload thinking the internet failed. The way out is fewer
/// channels or a plan (credit packs are not sold); the composer shows this
/// on a card with a plans button (launch audit B9).
const postLimitReachedCode = 'POST_LIMIT_REACHED';
const postCreditShortageMessage =
    'เครดิตโพสต์ไม่พอสำหรับช่องทางที่เลือก (ช่องทางละ 1 เครดิต) ลดช่องทาง หรืออัปเกรดแพ็กเกจ';
const postCreditShortageEnglishMessage =
    'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or upgrade your plan.';

/// Business is the top plan and credit packs are not sold, so its shortage
/// says to wait for next month's credits instead of upgrading (release
/// review 2026-12-10).
const postCreditShortageBusinessMessage =
    'เครดิตโพสต์ไม่พอสำหรับช่องทางที่เลือก (ช่องทางละ 1 เครดิต) ลดช่องทาง หรือรอเครดิตเดือนถัดไป';
const postCreditShortageBusinessEnglishMessage =
    "Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or wait for next month's credits.";

/// The Thai post credit shortage for the member's plan.
String postCreditShortageMessageFor({required bool business}) =>
    business ? postCreditShortageBusinessMessage : postCreditShortageMessage;

/// A post's account set is over the member's plan (409), the post named an
/// account set the server could not read (400), or a selected channel has no
/// account in that set any more (409).
const socialAccountLockedCode = 'SOCIAL_ACCOUNT_LOCKED';
const accountSetInvalidCode = 'ACCOUNT_SET_INVALID';
const platformTargetUnavailableCode = 'PLATFORM_TARGET_UNAVAILABLE';
const socialAccountLockedMessage =
    'ชุดบัญชีนี้เกินแพ็กเกจ จึงยังโพสต์ไม่ได้ เลือกบัญชีอื่นหรืออัปเกรดแพ็กเกจ';
const socialAccountLockedEnglishMessage =
    'This account set is over your plan, so it cannot post. Choose another account or upgrade.';
const accountSetInvalidMessage =
    'บัญชีที่เลือกเปลี่ยนไปแล้ว กรุณาเลือกบัญชีที่จะโพสต์อีกครั้ง';
const accountSetInvalidEnglishMessage =
    'The chosen account has changed. Choose the account to post to again.';
const platformTargetUnavailableMessage =
    'บางช่องทางที่เลือกไม่มีบัญชีให้โพสต์แล้ว กรุณาตรวจช่องทางแล้วลองอีกครั้ง';
const platformTargetUnavailableEnglishMessage =
    'A selected channel has no account to post to any more. Check your channels and try again.';

/// The API answers `409 SOCIAL_ACCOUNT_RECONNECT_REQUIRED` when the chosen
/// account was connected through the earlier publishing service and has to
/// be connected again. Nothing was queued. A failed post's platform result
/// can carry the same code as its error message.
const socialAccountReconnectRequiredCode = 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED';
const socialAccountReconnectRequiredMessage =
    'บัญชีที่เลือกต้องเชื่อมต่อใหม่ก่อนโพสต์ เชื่อมต่อบัญชีนี้อีกครั้งในหน้าเชื่อมต่อช่องทาง แล้วลองอีกครั้ง';
const socialAccountReconnectRequiredEnglishMessage =
    'The chosen account must be connected again before posting. Reconnect it on the Connect channels screen, then try again.';

/// The API answers `403 PLAN_PLATFORM_NOT_INCLUDED` when a free (Basic)
/// member connects or posts to a platform their plan does not include
/// (2026-12-01+, only while the free plan posts through its own service).
/// Nothing was created and no credit was used; a paid plan opens it.
const planPlatformNotIncludedCode = 'PLAN_PLATFORM_NOT_INCLUDED';
const planPlatformNotIncludedMessage =
    'ช่องทางที่เลือกใช้ได้เมื่อสมัครแพ็กเกจ อัปเกรดแพ็กเกจเพื่อโพสต์ช่องทางนี้ หรือเอาช่องทางนี้ออก';
const planPlatformNotIncludedEnglishMessage =
    'A selected channel needs a paid plan. Upgrade to post there, or remove that channel.';

/// The free plan's one-time welcome credits (2026-12-07+) cannot pay for a
/// post or an AI caption any more: they ran out inside their days, their
/// days ended, or the verified number already had them on another account.
/// Each way out is a plan, and nothing was sent or charged.
const freeWelcomeUsedUpMessage =
    'ใช้เครดิตฟรีครบแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ';
const freeWelcomeUsedUpEnglishMessage =
    'You have used all your free credits. Subscribe to a plan to keep posting.';
const freeWelcomeExpiredMessage =
    'เครดิตฟรีหมดอายุแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ';
const freeWelcomeExpiredEnglishMessage =
    'Your free credits have expired. Subscribe to a plan to keep posting.';
const freeWelcomePhoneAlreadyUsedMessage =
    'เบอร์นี้เคยรับเครดิตฟรีไปแล้ว สมัครแพ็กเกจเพื่อโพสต์ต่อ';
const freeWelcomePhoneAlreadyUsedEnglishMessage =
    'This phone number already received free credits. Subscribe to a plan to keep posting.';

/// Basic must verify a phone number before the welcome credits start.
const freeWelcomePhoneRequiredMessage =
    'ยืนยันเบอร์โทรก่อน จึงจะใช้เครดิตฟรีได้';
const freeWelcomePhoneRequiredEnglishMessage =
    'Verify your phone number to use your free credits.';

/// The Thai message for a welcome grant that cannot pay, or null when
/// [status] does not block (unknown, not applicable, or an older API).
/// An active grant that was refused has run out.
String? freeWelcomeBlockedMessage(FreeWelcomeStatus? status) =>
    switch (status) {
      FreeWelcomeStatus.active => freeWelcomeUsedUpMessage,
      FreeWelcomeStatus.expired => freeWelcomeExpiredMessage,
      FreeWelcomeStatus.phoneAlreadyUsed => freeWelcomePhoneAlreadyUsedMessage,
      FreeWelcomeStatus.phoneRequired => freeWelcomePhoneRequiredMessage,
      _ => null,
    };

/// What stops a Basic member's next post before anything is sent, from the
/// welcome grant the subscription reports: the phone, an ended grant, or
/// none left. Null while credits are left (a shortage for the chosen
/// channels keeps the usual message), for paid plans, and for servers
/// without the grant.
String? freeWelcomePostBlockedMessage(SubscriptionStatusResult subscription) {
  final welcome = subscription.basicFreeWelcome;
  if (welcome == null) return null;
  if (welcome.isActive) {
    return welcome.remainingPostUnits == 0 ? freeWelcomeUsedUpMessage : null;
  }
  return freeWelcomeBlockedMessage(welcome.status);
}

/// Whether [error] is a `402 POST_LIMIT_REACHED` about Basic's welcome
/// credits (2026-12-07+), whose way out is the plans screen.
bool isFreeWelcomeRefusal(Object error) =>
    error is ApiException &&
    error.code == postLimitReachedCode &&
    freeWelcomeBlockedMessage(error.freeWelcomeStatus) != null;

/// Whether [error] is the API's [planPlatformNotIncludedCode] answer, whose
/// way out is the plans screen.
bool isPlanPlatformNotIncluded(Object error) =>
    error is ApiException && error.code == planPlatformNotIncludedCode;

/// The API answers `409 UPLOAD_MEDIA_EXPIRED` when a new post names an
/// uploaded file that was deleted: files of finished posts after media
/// retention, and uploads no post uses about 8 days after they finished.
/// Nothing was queued or charged. The composer drops the draft's upload
/// receipt, so sending again uploads the clip again.
const uploadMediaExpiredCode = 'UPLOAD_MEDIA_EXPIRED';
const uploadMediaExpiredMessage =
    'ไฟล์คลิปที่อัปโหลดไว้หมดอายุและถูกลบแล้ว โพสต์นี้ยังไม่ถูกส่งและไม่ใช้เครดิตโพสต์ กดส่งอีกครั้ง ระบบจะอัปโหลดคลิปให้ใหม่';
const uploadMediaExpiredEnglishMessage =
    'The uploaded clip file expired and was deleted. This post was not sent and used no post credits. Send again and the clip will be uploaded again.';

/// The API answers `409 POST_ALREADY_PUBLISHED` to `DELETE /posts/:id` when at
/// least one channel already has the post: the post is kept with its results.
/// Channels still waiting may or may not have been cancelled (that depends on
/// the publisher), so the copy never says they were.
const postAlreadyPublishedCode = 'POST_ALREADY_PUBLISHED';
const postAlreadyPublishedMessage =
    'โพสต์นี้ขึ้นแล้วอย่างน้อย 1 ช่องทาง จึงเก็บโพสต์ไว้';
const postAlreadyPublishedEnglishMessage =
    'This post is already live on at least one channel, so it was kept.';

/// The API answers `403 APP_NOT_VERIFIED` when it checks app verification and
/// the request carried no valid token, for example from a modified copy or one
/// installed outside the stores. The account is fine, so this never signs the
/// customer out; installing the store version fixes it.
const appNotVerifiedCode = 'APP_NOT_VERIFIED';
const appNotVerifiedMessage =
    'ยืนยันแอป PostDee นี้ไม่ได้ กรุณาติดตั้งจาก Google Play หรือ App Store';
const appNotVerifiedEnglishMessage =
    "This copy of PostDee can't be verified. Install it from Google Play or the App Store.";

/// The API answers `409 PLATFORM_NOT_AVAILABLE` when a request names Threads
/// while the server cannot post there yet (API.md, "Threads"). Nothing was
/// stored, charged or queued. The server's fixed English message is the
/// English copy.
const platformNotAvailableCode = 'PLATFORM_NOT_AVAILABLE';
const threadsNotAvailableMessage = 'Threads ยังใช้ไม่ได้';
const threadsNotAvailableEnglishMessage = 'Threads is not available yet';

/// The answer to [firstCommentNotAvailableCode] (round 2, 2026-12-17): an
/// Instagram or Facebook post carried a first comment that this member's
/// posts there cannot have. Nothing was queued; removing the comment sends.
const firstCommentNotAvailableMessage =
    'คอมเมนต์แรกอัตโนมัติยังใช้กับบัญชีนี้ไม่ได้ ลบคอมเมนต์แรกแล้วลองอีกครั้ง';
const firstCommentNotAvailableEnglishMessage =
    'Automatic first comments are not available for this account yet. Remove the first comment and try again.';

/// The API answers `409 PLATFORM_DAILY_LIMIT_REACHED` when a post would put
/// more posts on one connected account inside a rolling 24 hours than the
/// platform allows (see [PlatformDailyLimitDetails]). Nothing was queued or
/// charged, so another time fixes it.
///
/// Each platform: the channel's normal label, then the platform that sets
/// the limit. Social platforms may be named; publishing providers never.
const _dailyLimitPlatformNames = <String, (String, String)>{
  'TIKTOK': ('TikTok', 'TikTok'),
  'YOUTUBE_SHORTS': ('YouTube Shorts', 'YouTube'),
  'INSTAGRAM_REELS': ('Instagram Reels', 'Instagram'),
  'FACEBOOK_REELS': ('Facebook Reels', 'Facebook'),
  'THREADS': ('Threads', 'Threads'),
};

const _unknownDailyLimitThaiMessage =
    'ช่องทางที่เลือกโพสต์ครบจำนวนต่อวันแล้ว ลองเลือกเวลาอื่น';
const _unknownDailyLimitEnglishMessage =
    'A selected channel has reached its daily post limit. Choose another time.';

String _dailyLimitText(
    {required String languageCode,
    required (String, String)? names,
    required int? limit,
    required bool draft}) {
  final isThai = languageCode == 'th';
  if (names == null) {
    return isThai
        ? _unknownDailyLimitThaiMessage
        : _unknownDailyLimitEnglishMessage;
  }
  final (label, owner) = names;
  if (limit == null) {
    if (isThai) {
      return draft
          ? '$label รับร่างครบจำนวนต่อวันของบัญชีนี้แล้ว ตามที่ $owner กำหนด ลองเลือกเวลาอื่น'
          : '$label โพสต์ครบจำนวนต่อวันของบัญชีนี้แล้ว ตามที่ $owner กำหนด ลองเลือกเวลาอื่น';
    }
    return draft
        ? '$label has reached its daily draft limit for this account. Choose another time.'
        : '$label has reached its daily post limit for this account. Choose another time.';
  }
  if (isThai) {
    return draft
        ? '$label รับร่างได้วันละไม่เกิน $limit คลิปต่อบัญชี ตามที่ $owner กำหนด ลองเลือกเวลาอื่น'
        : '$label โพสต์ได้วันละไม่เกิน $limit โพสต์ต่อบัญชี ตามที่ $owner กำหนด ลองเลือกเวลาอื่น';
  }
  return draft
      ? '$label accepts up to $limit drafts per account each day. Choose another time.'
      : '$label allows up to $limit posts per account each day. Choose another time.';
}

/// Thai for `th`, English otherwise (callers translate English for the
/// other interface languages). A missing or unknown platform gets a plain
/// "a selected channel" message; a missing limit drops the number.
String platformDailyLimitMessage(PlatformDailyLimitDetails? details,
        {required String languageCode}) =>
    _dailyLimitText(
        languageCode: languageCode,
        names: _dailyLimitPlatformNames[details?.platform],
        limit: details?.limit,
        draft: details?.draft == true);

/// True when [message] is a daily-limit message from
/// [platformDailyLimitMessage], in Thai or English.
bool isPlatformDailyLimitMessage(String message) =>
    _localizeDailyLimitMessage(message, 'th') != null;

/// Re-renders a daily-limit message saved in one language in another, or
/// returns null when [message] is not one.
String? _localizeDailyLimitMessage(String message, String languageCode) {
  if (message == _unknownDailyLimitThaiMessage ||
      message == _unknownDailyLimitEnglishMessage) {
    return languageCode == 'th'
        ? _unknownDailyLimitThaiMessage
        : _unknownDailyLimitEnglishMessage;
  }
  for (final names in _dailyLimitPlatformNames.values) {
    if (!message.startsWith('${names.$1} ')) continue;
    for (final draft in const [false, true]) {
      for (final limit in <int?>[null, _leadingLimit(message)]) {
        for (final source in const ['th', 'en']) {
          if (_dailyLimitText(
                  languageCode: source,
                  names: names,
                  limit: limit,
                  draft: draft) ==
              message) {
            return _dailyLimitText(
                languageCode: languageCode,
                names: names,
                limit: limit,
                draft: draft);
          }
        }
      }
    }
  }
  return null;
}

int? _leadingLimit(String message) {
  final match = RegExp(r' (\d{1,6}) ').firstMatch(message);
  final value = match == null ? null : int.tryParse(match.group(1)!);
  return value != null && value > 0 ? value : null;
}

/// Why reminder channels and automatic channels cannot go in one post:
/// the answer to `409 REMINDER_CHANNEL_SEPARATE_POST`, and what create post
/// says where it cannot send such a choice as one post per channel (a clip
/// set, or a draft whose clip was already uploaded for one combined post).
const reminderMixedSendMessage =
    'ช่องทางแบบแจ้งเตือนต้องโพสต์แยกจากช่องทางอัตโนมัติ เลือกช่องทางแบบใดแบบหนึ่งเท่านั้น';
const reminderMixedSendEnglishMessage =
    'Reminder channels must be posted separately from automatic channels. Choose channels of one kind only.';

/// Reminder channels (API 2026-12-16): answers of the reminder channel
/// routes, of `POST /posts` and of the member's reminder routes. Each is
/// one of the codes in `api_reminders.dart`.
const _reminderErrorMessages = <String, (String, String)>{
  reminderChannelsDisabledCode: (
    'ตอนนี้ยังใช้ช่องทางแจ้งเตือนไม่ได้ ลองใหม่ภายหลัง',
    'Reminder channels are not available right now. Please try again later.'
  ),
  reminderChannelSeparatePostCode: (
    reminderMixedSendMessage,
    reminderMixedSendEnglishMessage
  ),
  reminderChannelAppUpdateRequiredCode: (
    'อัปเดต PostDee เพื่อโพสต์ลงช่องทางแจ้งเตือน',
    'Update PostDee to post to reminder channels.'
  ),
  // The set already has an account of this kind (since 2026-12-18).
  socialSlotOccupiedCode: (
    'บัญชีนี้มีช่องทางแบบนี้แล้ว ลบอันเดิมก่อน หรือเพิ่มในบัญชีอื่น',
    'This account already has this kind of channel. Remove it first, or add it to another account.'
  ),
  reminderChannelNameInvalidCode: (
    'ตั้งชื่อยาว 1 ถึง 60 ตัวอักษร',
    'Use a name of 1 to 60 characters.'
  ),
  reminderChannelNotFoundCode: (
    'ไม่พบช่องทางแจ้งเตือนนี้แล้ว รีเฟรชแล้วลองอีกครั้ง',
    'This reminder channel is gone. Refresh and try again.'
  ),
  reminderPostNotFoundCode: (
    'ไม่พบโพสต์นี้แล้ว',
    'This post could not be found.'
  ),
  reminderNotDueCode: (
    'ยังไม่ถึงเวลาโพสต์นี้ รอการแจ้งเตือนก่อน',
    "It isn't time for this post yet. Wait for the reminder."
  ),
  reminderAlreadyFinishedCode: (
    'โพสต์นี้มีผลแล้ว ดูผลล่าสุดด้านบน',
    'This post already has a result. See the latest one above.'
  ),
};

/// The app's own words for a reminder answer [code]; null for other codes.
String? reminderApiErrorMessage(String? code, {required bool isThai}) {
  final pair = _reminderErrorMessages[code];
  if (pair == null) return null;
  return isThai ? pair.$1 : pair.$2;
}

final _apiErrorTranslations = <String, String>{
  apiUnavailableMessage:
      'PostDee is temporarily unavailable. Please try again later.',
  apiTimeoutMessage: 'The request took too long. Please try again.',
  networkUnavailableMessage:
      'Cannot connect to PostDee. Check your internet connection and try again.',
  'กรุณาเข้าสู่ระบบใหม่ แล้วลองอีกครั้ง': 'Please sign in again and retry.',
  'กดถี่เกินไป รอสักครู่แล้วลองใหม่':
      'Too many tries in a short time. Wait a moment and try again.',
  'ทำรายการไม่สำเร็จ ลองใหม่อีกครั้ง':
      'Could not complete the action. Please try again.',
  postCreditShortageMessage: postCreditShortageEnglishMessage,
  postCreditShortageBusinessMessage: postCreditShortageBusinessEnglishMessage,
  socialAccountLockedMessage: socialAccountLockedEnglishMessage,
  accountSetInvalidMessage: accountSetInvalidEnglishMessage,
  platformTargetUnavailableMessage: platformTargetUnavailableEnglishMessage,
  uploadMediaExpiredMessage: uploadMediaExpiredEnglishMessage,
  postAlreadyPublishedMessage: postAlreadyPublishedEnglishMessage,
  socialAccountReconnectRequiredMessage:
      socialAccountReconnectRequiredEnglishMessage,
  appNotVerifiedMessage: appNotVerifiedEnglishMessage,
  threadsNotAvailableMessage: threadsNotAvailableEnglishMessage,
  firstCommentNotAvailableMessage: firstCommentNotAvailableEnglishMessage,
  planPlatformNotIncludedMessage: planPlatformNotIncludedEnglishMessage,
  freeWelcomeUsedUpMessage: freeWelcomeUsedUpEnglishMessage,
  freeWelcomeExpiredMessage: freeWelcomeExpiredEnglishMessage,
  freeWelcomePhoneAlreadyUsedMessage: freeWelcomePhoneAlreadyUsedEnglishMessage,
  freeWelcomePhoneRequiredMessage: freeWelcomePhoneRequiredEnglishMessage,
  for (final pair in _reminderErrorMessages.values) pair.$1: pair.$2,
};

/// Shared app-owned API copy. Unknown text is left intact so this translator
/// never rewrites customer content; error renderers apply the notice guard.
String localizeApiErrorMessage(String message, String languageCode) {
  final dailyLimit = _localizeDailyLimitMessage(message, languageCode);
  if (dailyLimit != null) {
    return languageCode == 'th'
        ? dailyLimit
        : translatePostDeeEnglish(languageCode, dailyLimit);
  }
  if (languageCode != 'th') {
    final english = _apiErrorTranslations[message] ??
        (_apiErrorTranslations.containsValue(message) ? message : null);
    return english == null ? message : translatePostDeeEnglish(languageCode, english);
  }
  for (final entry in _apiErrorTranslations.entries) {
    if (entry.value == message) return entry.key;
  }
  return message;
}

/// Call only for app-owned notices, after translation, never for user content.
String ensureNoticeLanguage(String message, String languageCode,
    String fallbackThai, String fallbackEnglish) {
  final containsThai = RegExp(r'[\u0E00-\u0E7F]').hasMatch(message);
  if (languageCode == 'th') return containsThai ? message : fallbackThai;
  return translatePostDeeEnglish(
      languageCode, containsThai ? fallbackEnglish : message);
}

/// [business] is true for a Business member: a post credit shortage then
/// says to wait for next month instead of upgrading.
String apiErrorMessage(
  Object error, {
  String? fallbackMessage,
  required String languageCode,
  bool business = false,
}) => translatePostDeeEnglish(languageCode, _apiErrorMessage(error,
    fallbackMessage: fallbackMessage,
    languageCode: languageCode,
    business: business));

String _apiErrorMessage(
  Object error, {
  String? fallbackMessage,
  required String languageCode,
  required bool business,
}) {
  final isThai = languageCode == 'th';
  final fallback = fallbackMessage ??
      (isThai
          ? 'ทำรายการไม่สำเร็จ ลองใหม่อีกครั้ง'
          : 'Could not complete the action. Please try again.');
  if (error is TimeoutException ||
      (error is ApiException &&
          (error.code == apiRequestTimeoutCode || error.statusCode == 408))) {
    return isThai
        ? apiTimeoutMessage
        : 'The request took too long. Please try again.';
  }
  if (isConnectionFailure(error)) {
    return isThai
        ? networkUnavailableMessage
        : 'Cannot connect to PostDee. Check your internet connection and try again.';
  }
  if (error is! ApiException) return fallback;
  if (error.code == appNotVerifiedCode) {
    return isThai ? appNotVerifiedMessage : appNotVerifiedEnglishMessage;
  }
  if (error.code == postLimitReachedCode ||
      error.code == 'PAID_PLAN_REQUIRED') {
    final welcome = freeWelcomeBlockedMessage(error.freeWelcomeStatus);
    if (welcome != null) {
      return isThai ? welcome : _apiErrorTranslations[welcome]!;
    }
  }
  if (error.code == postLimitReachedCode) {
    final thai = postCreditShortageMessageFor(business: business);
    return isThai ? thai : _apiErrorTranslations[thai]!;
  }
  if (error.code == socialAccountLockedCode) {
    return isThai
        ? socialAccountLockedMessage
        : socialAccountLockedEnglishMessage;
  }
  if (error.code == accountSetInvalidCode) {
    return isThai ? accountSetInvalidMessage : accountSetInvalidEnglishMessage;
  }
  if (error.code == platformTargetUnavailableCode) {
    return isThai
        ? platformTargetUnavailableMessage
        : platformTargetUnavailableEnglishMessage;
  }
  if (error.code == socialAccountReconnectRequiredCode) {
    return isThai
        ? socialAccountReconnectRequiredMessage
        : socialAccountReconnectRequiredEnglishMessage;
  }
  if (error.code == platformNotAvailableCode) {
    return isThai
        ? threadsNotAvailableMessage
        : threadsNotAvailableEnglishMessage;
  }
  if (error.code == firstCommentNotAvailableCode) {
    return isThai
        ? firstCommentNotAvailableMessage
        : firstCommentNotAvailableEnglishMessage;
  }
  if (error.code == planPlatformNotIncludedCode) {
    return isThai
        ? planPlatformNotIncludedMessage
        : planPlatformNotIncludedEnglishMessage;
  }
  if (error.code == uploadMediaExpiredCode) {
    return isThai ? uploadMediaExpiredMessage : uploadMediaExpiredEnglishMessage;
  }
  if (reminderApiErrorMessage(error.code, isThai: isThai) case final message?) {
    return message;
  }
  if (error.code == postAlreadyPublishedCode) {
    return isThai
        ? postAlreadyPublishedMessage
        : postAlreadyPublishedEnglishMessage;
  }
  if (error.code == platformDailyLimitReachedCode) {
    return platformDailyLimitMessage(error.platformDailyLimit,
        languageCode: isThai ? 'th' : 'en');
  }
  if (error.statusCode != null && error.statusCode! >= 500) {
    return isThai
        ? apiUnavailableMessage
        : 'PostDee is temporarily unavailable. Please try again later.';
  }
  if (error.statusCode == 401) {
    return isThai
        ? 'กรุณาเข้าสู่ระบบใหม่ แล้วลองอีกครั้ง'
        : 'Please sign in again and retry.';
  }
  if (error.statusCode == 429) {
    return isThai
        ? 'กดถี่เกินไป รอสักครู่แล้วลองใหม่'
        : 'Too many tries in a short time. Wait a moment and try again.';
  }
  // Keep useful Thai validation copy, without exposing raw provider/HTML errors.
  if (isThai &&
      RegExp(r'[\u0E00-\u0E7F]').hasMatch(error.message) &&
      !error.message.contains('<') &&
      !error.message.contains('Exception')) {
    return error.message;
  }
  return fallback;
}
