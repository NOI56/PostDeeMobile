import 'package:flutter/widgets.dart';

import 'postdee_copy_background_send.dart';
import 'postdee_copy_business_credits.dart';
import 'postdee_copy_catalog_gaps.dart';
import 'postdee_copy_clip_file_gone.dart';
import 'postdee_copy_facebook_page.dart';
import 'postdee_copy_channel_ready.dart';
import 'postdee_copy_connect_first_guide.dart';
import 'postdee_copy_clear_failures.dart';
import 'postdee_copy_full_check.dart';
import 'postdee_copy_notice_card.dart';
import 'postdee_copy_web_post_panel.dart';
import 'postdee_copy_web_composer_batch2.dart';
import 'postdee_copy_web_home_connect.dart';
import 'postdee_copy_web_calendar_posts_batch2.dart';
import 'postdee_copy_web_sign_in_account_batch2.dart';
import 'postdee_copy_web_composer_polish.dart';
import 'postdee_copy_web_home_polish.dart';
import 'postdee_copy_web_calendar_polish.dart';
import 'postdee_copy_web_pages_polish.dart';
import 'postdee_copy_web_time_zone.dart';
import 'postdee_copy_first_post.dart';
import 'postdee_copy_clip_gallery.dart';
import 'postdee_copy_cloud_clip.dart';
import 'postdee_copy_clip_edit.dart';
import 'postdee_copy_common.dart';
import 'postdee_copy_draft_account_set.dart';
import 'postdee_copy_es.dart';
import 'postdee_copy_extra_set_lowering.dart';
import 'postdee_copy_free_welcome.dart';
import 'postdee_copy_ja.dart';
import 'postdee_copy_japan_seller.dart';
import 'postdee_copy_notifications.dart';
import 'postdee_copy_payment_pending.dart';
import 'postdee_copy_plan_cards.dart';
import 'postdee_copy_plan_sales.dart';
import 'postdee_copy_account.dart';
import 'postdee_copy_uploader.dart';
import 'postdee_copy_store.dart';
import 'postdee_copy_support_media.dart';
import 'postdee_copy_threads.dart';
import 'postdee_copy_posts.dart';
import 'postdee_copy_pt.dart';
import 'postdee_copy_post_stats.dart';
import 'postdee_copy_trim.dart';
import 'postdee_copy_instagram_pro_account.dart';
import 'postdee_copy_instagram_sign_in.dart';
import 'postdee_copy_youtube_channel.dart';
import 'postdee_copy_connect_other_account.dart';
import 'postdee_copy_connect_account_type.dart';
import 'postdee_copy_reminders.dart';
import 'postdee_localizations.dart';
import 'postdee_ui_languages.dart';
import 'postdee_copy_profile_photo.dart';
import 'postdee_copy_connect_again.dart';
import 'postdee_copy_clip_group_retime.dart';

String postDeeLanguageCode(BuildContext context) =>
    Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
        ?.locale
        .languageCode ??
    'th';

String postDeeText(BuildContext context, String thai, String english) =>
    postDeeTextForLocale(postDeeLanguageCode(context), thai, english);

String postDeeTextForLocale(String languageCode, String thai, String english) =>
    languageCode == 'th'
        ? thai
        : translatePostDeeEnglish(languageCode, english);

/// Only explicitly app-owned UI copy may enter this function. It never runs
/// over a widget tree, customer captions, shop text, templates or chat messages.
/// Unknown text stays byte-for-byte intact.
String translatePostDeeEnglish(String languageCode, String message) {
  final code = postDeeCanonicalLanguageCode(languageCode);
  final catalog = postDeeUiTranslationsByLanguage[code];
  if (catalog == null) return message;
  final direct = catalog[message];
  if (direct != null) return direct;
  for (final template in _templatesFor(code, catalog)) {
    final match = template.pattern.firstMatch(message);
    if (match == null || match.end != message.length) continue;
    final values = <String, String>{};
    var valid = true;
    for (var i = 0; i < template.names.length; i++) {
      final name = template.names[i];
      final value = match.group(i + 1)!;
      if (values.containsKey(name) && values[name] != value) {
        valid = false;
        break;
      }
      values[name] = value;
    }
    if (!valid) continue;
    return template.copy.replaceAllMapped(
        _placeholder, (token) => values[token.group(1)] ?? token.group(0)!);
  }
  return message;
}

/// The Vietnamese and Filipino copy, stored as (Vietnamese, Filipino) pairs
/// keyed by the English source. Its keys are also the master list of
/// app-owned English messages that every other language translates.
final postDeeUiTranslations = Map<String, (String, String)>.unmodifiable({
  ...accountUiTranslations,
  ...profilePhotoUiTranslations,
  ...connectAgainUiTranslations,
  ...clipGroupRetimeUiTranslations,
  ...uploaderUiTranslations,
  ...trimUiTranslations,
  ...clipEditUiTranslations,
  ...threadsUiTranslations,
  ...storeUiTranslations,
  ...postUiTranslations,
  ...postStatsUiTranslations,
  ...draftAccountSetUiTranslations,
  ...notificationUiTranslations,
  ...supportMediaUiTranslations,
  ...japanSellerUiTranslations,
  ...planSalesUiTranslations,
  ...planCardsUiTranslations,
  ...freeWelcomeUiTranslations,
  ...businessCreditsUiTranslations,
  ...extraSetLoweringUiTranslations,
  ...paymentPendingUiTranslations,
  ...backgroundSendUiTranslations,
  ...clipFileGoneUiTranslations,
  ...facebookPageUiTranslations,
  ...channelReadyUiTranslations,
  ...firstPostUiTranslations,
  ...connectFirstGuideUiTranslations,
  ...noticeCardUiTranslations,
  ...clearFailureUiTranslations,
  ...fullCheckUiTranslations,
  ...webPostPanelUiTranslations,
  ...webComposerBatch2UiTranslations,
  ...webHomeConnectUiTranslations,
  ...webCalendarPostsBatch2UiTranslations,
  ...webSignInAccountBatch2UiTranslations,
  ...webComposerPolishUiTranslations,
  ...webHomePolishUiTranslations,
  ...webCalendarPolishUiTranslations,
  ...webPagesPolishUiTranslations,
  ...webTimeZoneUiTranslations,
  ...youTubeChannelUiTranslations,
  ...instagramSignInUiTranslations,
  ...instagramProAccountUiTranslations,
  ...connectOtherAccountUiTranslations,
  ...connectAccountTypeUiTranslations,
  ...remindersUiTranslations,
  ...cloudClipUiTranslations,
  ...clipGalleryUiTranslations,
  ...catalogGapUiTranslations,
  ...commonUiTranslations,
});

/// English source -> translated copy, one catalog per interface language
/// other than Thai (written inline at each call site) and English (the
/// source). A language without a catalog, or a message missing from one,
/// shows the English text.
///
/// To add a language, give it a `Map<String, String>` catalog here keyed by
/// the same English messages; see `docs/ADDING_A_UI_LANGUAGE.md`.
final Map<String, Map<String, String>> postDeeUiTranslationsByLanguage =
    Map.unmodifiable({
  'vi': _pairSide((pair) => pair.$1),
  'tl': _pairSide((pair) => pair.$2),
  'ja': japaneseUiTranslations,
  'es': spanishUiTranslations,
  'pt': portugueseUiTranslations,
});

Map<String, String> _pairSide(String Function((String, String) pair) side) =>
    Map.unmodifiable({
      for (final entry in postDeeUiTranslations.entries)
        entry.key: side(entry.value),
    });

/// English messages of the master list that [languageCode] does not
/// translate yet. Empty for a complete catalog; every message for a
/// language without a catalog.
List<String> postDeeMissingUiTranslations(String languageCode) {
  final catalog =
      postDeeUiTranslationsByLanguage[postDeeCanonicalLanguageCode(languageCode)];
  return [
    for (final english in postDeeUiTranslations.keys)
      if (catalog == null || !catalog.containsKey(english)) english,
  ];
}

final _placeholder = RegExp(r'\{([a-zA-Z][a-zA-Z0-9_]*)\}');

class _CopyTemplate {
  _CopyTemplate(this.pattern, this.names, this.copy, this.specificity);
  final RegExp pattern;
  final List<String> names;
  final String copy;
  final int specificity;
}

final _templateCache = <String, List<_CopyTemplate>>{};

List<_CopyTemplate> _templatesFor(String code, Map<String, String> catalog) =>
    _templateCache[code] ??= _buildTemplates(catalog);

List<_CopyTemplate> _buildTemplates(Map<String, String> catalog) {
  final result = <_CopyTemplate>[];
  for (final entry in catalog.entries) {
    final tokens = _placeholder.allMatches(entry.key).toList();
    if (tokens.isEmpty) continue;
    final literal = entry.key.replaceAll(_placeholder, '');
    // A bare placeholder would turn this into a translator for arbitrary data.
    if (!RegExp('[a-zA-Z]').hasMatch(literal)) continue;
    final pattern = StringBuffer('^');
    var offset = 0;
    for (final token in tokens) {
      pattern.write(RegExp.escape(entry.key.substring(offset, token.start)));
      pattern.write('(.*?)');
      offset = token.end;
    }
    pattern.write(RegExp.escape(entry.key.substring(offset)));
    pattern.write(r'$');
    result.add(_CopyTemplate(
      RegExp(pattern.toString(), dotAll: true),
      tokens.map((token) => token.group(1)!).toList(),
      entry.value,
      literal.length,
    ));
  }
  result.sort((a, b) => b.specificity.compareTo(a.specificity));
  return result;
}
