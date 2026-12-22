import '../../core/network/postdee_api_client.dart';
import '../../core/localization/postdee_text.dart';

String? postDeliveryOutcomeLabel(
  String? value, {
  bool compact = false,
  String languageCode = 'th',
}) {
  if (value == null) return null;
  final isThai = languageCode == 'th';
  final label = switch (value.trim().toUpperCase()) {
    'DRAFT' => isThai ? 'ส่งเป็นร่าง' : 'Sent as draft',
    'PRIVATE' => isThai ? 'ส่วนตัว' : 'Private',
    // The short Thai word keeps the Home pill on one line.
    'UNLISTED' => isThai
        ? (compact ? 'ไม่สาธารณะ' : 'ไม่เป็นสาธารณะ')
        : 'Unlisted',
    'LIVE' => isThai ? (compact ? 'เผยแพร่' : 'เผยแพร่แล้ว') : 'Published',
    _ => isThai ? 'ไม่ทราบผล' : 'Result unknown',
  };
  return translatePostDeeEnglish(languageCode, label);
}

/// The server's text on a channel whose result it could not confirm. Its row
/// is saved as failed, but the clip may be there.
const publishResultUnconfirmedError =
    'Publishing result could not be confirmed. Check the platform before trying again.';

bool isKnownDeliveryOutcome(String? value) => const {
      'DRAFT',
      'PRIVATE',
      'UNLISTED',
      'LIVE',
    }.contains(value?.trim().toUpperCase());

bool isPublishedDeliveryOutcome(String? value) => const {
      'PRIVATE',
      'UNLISTED',
      'LIVE',
    }.contains(value?.trim().toUpperCase());

bool hasUnconfirmedDeliveryOutcome(Iterable<PostPlatformResult> results) =>
    results.any(
      (result) =>
          result.deliveryOutcome != null &&
          !isKnownDeliveryOutcome(result.deliveryOutcome),
    );

String? aggregatePostDeliveryOutcomeLabel(
  Iterable<PostPlatformResult> results, {
  bool compact = false,
  String languageCode = 'th',
}) {
  final label = _aggregatePostDeliveryOutcomeLabel(results,
      compact: compact, languageCode: languageCode);
  return label == null ? null : translatePostDeeEnglish(languageCode, label);
}

String? _aggregatePostDeliveryOutcomeLabel(
  Iterable<PostPlatformResult> results, {
  bool compact = false,
  String languageCode = 'th',
}) {
  final isThai = languageCode == 'th';
  final resultList = results.toList(growable: false);
  final publishedCount = resultList
      .where((result) => result.status.trim().toUpperCase() == 'PUBLISHED')
      .length;
  final failedCount = resultList
      .where((result) => result.status.trim().toUpperCase() == 'FAILED')
      .length;

  if (publishedCount > 0 && failedCount > 0) {
    return isThai
        ? (compact ? 'ส่งบางส่วน' : 'ส่งสำเร็จบางช่องทาง')
        // English has one short word for both sizes; the longer
        // "Delivered to some channels" did not fit the Post details pill.
        : 'Partly delivered';
  }
  if (resultList.isEmpty || publishedCount != resultList.length) {
    return null;
  }

  if (hasUnconfirmedDeliveryOutcome(resultList)) {
    return isThai ? 'ไม่ทราบผล' : 'Result unknown';
  }

  final outcomes = resultList
      .map((result) => result.deliveryOutcome?.trim().toUpperCase())
      .whereType<String>()
      .where((value) => value.isNotEmpty)
      .toSet();
  if (outcomes.isEmpty) return null;
  if (outcomes.length == 1) {
    return postDeliveryOutcomeLabel(outcomes.single,
        compact: compact, languageCode: languageCode);
  }
  // Channels that landed differently (public on one, private or a draft on
  // another) read as plainly delivered; each channel's row shows how it landed.
  return isThai ? 'ส่งสำเร็จ' : 'Delivered';
}

bool isProviderDraftOutcome(String? value) =>
    value?.trim().toUpperCase() == 'DRAFT';
