import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../shared/postdee_date_format.dart';

/// Customer copy for the free plan's one-time welcome credits (owner
/// decision 2026-12-07). Numbers and dates come from the server's
/// `freeWelcome` (the default offer when it is missing) through the
/// `{placeholders}` of the copy catalogs; nothing here says "per month".
/// Every function takes the interface language code.

/// The welcome end date in the member's time zone, with the year.
String freeWelcomeDate(DateTime value, String languageCode) =>
    postDeeDate(value, languageCode: languageCode);

/// "Verify your phone to get 5 free post credits and 5 free AI caption
/// credits for 30 days": the offer before the phone is verified.
String freeWelcomeOfferText(String languageCode, FreeWelcome? welcome) {
  final posts = welcome?.postUnits ?? FreeWelcome.defaultPostUnits;
  final captions = welcome?.aiCaptions ?? FreeWelcome.defaultAiCaptions;
  final days = welcome?.days ?? FreeWelcome.defaultDays;
  return postDeeTextForLocale(
      languageCode,
      'ยืนยันเบอร์โทรเพื่อรับ $posts เครดิตโพสต์และ $captions เครดิตแคปชั่น AI ฟรี ใช้ได้ $days วัน',
      'Verify your phone to get $posts free post credits and $captions free AI caption credits for $days days');
}

/// The Basic card on the plans screen.
String freeWelcomePlanFeatureText(String languageCode, FreeWelcome? welcome) {
  final posts = welcome?.postUnits ?? FreeWelcome.defaultPostUnits;
  final captions = welcome?.aiCaptions ?? FreeWelcome.defaultAiCaptions;
  final days = welcome?.days ?? FreeWelcome.defaultDays;
  return postDeeTextForLocale(
      languageCode,
      'ฟรี $posts โพสต์ + $captions แคปชั่น AI ใช้ได้ $days วันหลังยืนยันเบอร์',
      'Free: $posts posts + $captions AI captions for $days days after phone verification');
}

/// Shown right after verifying while the grant runs.
String freeWelcomeClaimedText(String languageCode, DateTime expiresAt) {
  final thai = freeWelcomeDate(expiresAt, 'th');
  final local = freeWelcomeDate(expiresAt, languageCode);
  return postDeeTextForLocale(languageCode, 'รับเครดิตฟรีแล้ว ใช้ได้ถึง $thai',
      'Free credits received. Use them by $local.');
}

/// Home, the post credit strip and Account while the grant runs.
String freeWelcomePostsLeftText(
    String languageCode, int count, DateTime? expiresAt) {
  if (expiresAt == null) {
    return postDeeTextForLocale(languageCode, 'เครดิตฟรีเหลือ $count โพสต์',
        'Free post credits left: $count');
  }
  final thai = freeWelcomeDate(expiresAt, 'th');
  final local = freeWelcomeDate(expiresAt, languageCode);
  return postDeeTextForLocale(
      languageCode,
      'เครดิตฟรีเหลือ $count โพสต์ ใช้ได้ถึง $thai',
      'Free post credits left: $count, until $local');
}

/// The AI caption credit strip of a Basic member while the grant runs.
String freeWelcomeCaptionsUntilText(String languageCode, DateTime expiresAt) {
  final thai = freeWelcomeDate(expiresAt, 'th');
  final local = freeWelcomeDate(expiresAt, languageCode);
  return postDeeTextForLocale(languageCode,
      'เครดิตแคปชั่นฟรี ใช้ได้ถึง $thai', 'Free caption credits last until $local');
}

/// The line a Basic member's plan summary shows for [welcome]: the offer
/// before verifying, what is left while it runs, and why posting stopped
/// once it cannot pay. Every stopped state ends with the way out (a plan).
String freeWelcomeSummaryText(String languageCode, FreeWelcome welcome) {
  switch (welcome.status) {
    case FreeWelcomeStatus.phoneRequired:
      return freeWelcomeOfferText(languageCode, welcome);
    case FreeWelcomeStatus.active when welcome.remainingPostUnits > 0:
      return freeWelcomePostsLeftText(
          languageCode, welcome.remainingPostUnits, welcome.expiresAt);
    default:
      return localizeApiErrorMessage(
          freeWelcomeBlockedMessage(welcome.status) ?? freeWelcomeUsedUpMessage,
          languageCode);
  }
}

/// Whether [freeWelcomeSummaryText] names a stop (a plan is the way out)
/// rather than the offer or a balance.
bool freeWelcomeIsBlocked(FreeWelcome welcome) =>
    welcome.status != FreeWelcomeStatus.phoneRequired &&
    !(welcome.isActive && welcome.remainingPostUnits > 0);
