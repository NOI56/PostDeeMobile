import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../legal/legal_document_screen.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// Remembers, per signed-in account on this device, that the seller agreed to
/// send clip data to the external AI caption providers. App Store guideline
/// 5.1.2(i) asks for explicit permission before personal data is shared with
/// a third-party AI. The seller can withdraw it on the Account page.
abstract interface class AiCaptionConsentStore {
  Future<bool> hasConsent(String ownerUserId);
  Future<void> saveConsent(String ownerUserId);
  Future<void> withdrawConsent(String ownerUserId);
}

class SharedPreferencesAiCaptionConsentStore implements AiCaptionConsentStore {
  const SharedPreferencesAiCaptionConsentStore({
    Future<SharedPreferences> Function()? loadPreferences,
  }) : _loadPreferences = loadPreferences;

  final Future<SharedPreferences> Function()? _loadPreferences;

  static String _key(String owner) =>
      'postdee.ai_caption_consent.v1.${Uri.encodeComponent(owner)}';

  Future<SharedPreferences> _preferences() =>
      (_loadPreferences ?? SharedPreferences.getInstance)();

  @override
  Future<bool> hasConsent(String ownerUserId) async {
    if (ownerUserId.isEmpty) return false;
    return (await _preferences()).getBool(_key(ownerUserId)) ?? false;
  }

  @override
  Future<void> saveConsent(String ownerUserId) async {
    if (ownerUserId.isEmpty) return;
    await (await _preferences()).setBool(_key(ownerUserId), true);
  }

  @override
  Future<void> withdrawConsent(String ownerUserId) async {
    if (ownerUserId.isEmpty) return;
    await (await _preferences()).remove(_key(ownerUserId));
  }
}

/// Test-only replacement for the default store. Release builds ignore it.
AiCaptionConsentStore? debugAiCaptionConsentStoreOverride;

AiCaptionConsentStore resolveAiCaptionConsentStore(
    AiCaptionConsentStore? store) {
  if (store != null) return store;
  AiCaptionConsentStore? override;
  assert(() {
    override = debugAiCaptionConsentStoreOverride;
    return true;
  }());
  return override ?? const SharedPreferencesAiCaptionConsentStore();
}

/// Returns true when the seller agreed now or on an earlier caption. A failed
/// read asks again instead of sending, and a failed save still honours the
/// answer given now. [fromSettings] words the question for the Account page,
/// where agreeing does not start a caption.
Future<bool> ensureAiCaptionConsent(
  BuildContext context, {
  required String? ownerUserId,
  required AiCaptionConsentStore store,
  bool fromSettings = false,
}) async {
  final owner = ownerUserId ?? '';
  try {
    if (await store.hasConsent(owner)) return true;
  } catch (_) {
    // Ask again below.
  }
  if (!context.mounted) return false;
  final agreed = await showDialog<bool>(
        context: context,
        builder: (_) => AiCaptionConsentDialog(fromSettings: fromSettings),
      ) ??
      false;
  if (agreed) {
    try {
      await store.saveConsent(owner);
    } catch (_) {
      // The answer still applies to this caption.
    }
  }
  return agreed;
}

class AiCaptionConsentDialog extends StatelessWidget {
  const AiCaptionConsentDialog({this.fromSettings = false, super.key});

  final bool fromSettings;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final bodyStyle = AppTheme.bodyText.copyWith(
      color: AppTheme.textSecondary,
      height: 1.5,
    );
    final items = [
      text('เสียงจากคลิป', 'Audio from the clip'),
      text('ภาพนิ่งที่คัดจากคลิป', 'Still frames taken from the clip'),
      text('วิดีโอตัวอย่างของคลิป เมื่อใช้โหมดฉลาดพิเศษ',
          'A preview video of the clip in Smart mode'),
      text('ข้อความที่คุณบอก AI รวมถึงภาษาและช่องทางที่คุณเลือก',
          'Your instructions to AI, language and chosen channels'),
    ];
    return AlertDialog(
      key: const ValueKey('ai-caption-consent'),
      title: PostDeeBalancedWrap(child: Text(text('ให้ AI ช่วยเขียนแคปชั่น', 'Let AI write your caption'))),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PostDeeBalancedWrap(child: Text(
            text(
                'PostDee จะส่งข้อมูลจากคลิปนี้ไปยังผู้ให้บริการ AI ภายนอก ซึ่งรวมถึง Google เพื่อเขียนแคปชั่น แฮชแท็ก และประโยคเปิด และอาจส่งเสียงไปยังผู้ให้บริการถอดเสียงภายนอกเป็นทางสำรอง',
                'To write captions, hashtags and hooks, PostDee sends data from this clip to an external AI provider, including Google. Audio may also go to an external transcription provider as a backup.'),
            style: bodyStyle,
          )),
          const SizedBox(height: AppTheme.spaceSm),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.spaceXs),
              child: PostDeeBalancedWrap(child: Text('• $item', style: bodyStyle)),
            ),
          const SizedBox(height: AppTheme.spaceSm),
          PostDeeBalancedWrap(child: Text(
            text(
                'ถามครั้งเดียวต่อบัญชี ถอนความยินยอมได้ที่หน้าบัญชี อ่านรายละเอียดได้ในนโยบายความเป็นส่วนตัว',
                'We ask once per account. You can withdraw your consent in the Account tab. See the privacy policy for details.'),
            style: bodyStyle.copyWith(
              fontSize: AppTheme.fontCaption,
              color: AppTheme.textMuted,
            ),
          )),
          TextButton(
            key: const ValueKey('ai-caption-consent-privacy'),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              foregroundColor: AppTheme.accentCyanInk,
              textStyle: AppTheme.uiFont(
                  fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w600),
            ),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const LegalDocumentScreen(
                    document: PostDeeLegalDocuments.privacyPolicy))),
            child: PostDeeBalancedWrap(child: Text(text('นโยบายความเป็นส่วนตัว', 'Privacy policy'))),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('ai-caption-consent-decline'),
          onPressed: () => Navigator.of(context).pop(false),
          child: PostDeeBalancedWrap(child: Text(text('ไม่ใช่ตอนนี้', 'Not now'))),
        ),
        PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('ai-caption-consent-agree'),
            onPressed: () => Navigator.of(context).pop(true),
            child: PostDeeBalancedWrap(child: Text(fromSettings
                ? text('ยอมรับ', 'Agree')
                : text('ยอมรับและเขียนแคปชั่น', 'Agree and write caption'))),
          ),
        ),
      ],
    );
  }
}

/// Asks before withdrawing. Posting and writing captions by hand keep working.
Future<bool> confirmAiCaptionConsentWithdrawal(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => const AiCaptionConsentWithdrawDialog(),
    ) ??
    false;

class AiCaptionConsentWithdrawDialog extends StatelessWidget {
  const AiCaptionConsentWithdrawDialog({super.key});

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return AlertDialog(
      key: const ValueKey('ai-caption-consent-withdraw'),
      title: PostDeeBalancedWrap(child: Text(text('ถอนความยินยอม AI', 'Withdraw AI consent'))),
      content: PostDeeBalancedWrap(child: Text(
        text(
            'PostDee จะหยุดส่งข้อมูลคลิปให้ผู้ให้บริการ AI ภายนอก จนกว่าคุณจะยอมรับอีกครั้งตอนให้ AI เขียนแคปชั่น การโพสต์และการเขียนแคปชั่นเองยังใช้ได้ตามปกติ',
            'PostDee will stop sending clip data to external AI providers until you agree again when you ask AI to write a caption. Posting and writing captions yourself still work as usual.'),
        style: AppTheme.bodyText.copyWith(
          color: AppTheme.textSecondary,
          height: 1.5,
        ),
      )),
      actions: [
        TextButton(
          key: const ValueKey('ai-caption-consent-withdraw-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: PostDeeBalancedWrap(child: Text(text('ยกเลิก', 'Cancel'))),
        ),
        PostDeePressFeedback(
          child: FilledButton(
            key: const ValueKey('ai-caption-consent-withdraw-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: PostDeeBalancedWrap(child: Text(text('ถอนความยินยอม', 'Withdraw'))),
          ),
        ),
      ],
    );
  }
}
