import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../uploader/channel_presets.dart';
import 'web_composer_text.dart';

/// Saved channel sets on the website's create-post page (competitor study
/// 2026-12-22): the same up-to-three sets a member saves on the phone's
/// channels step (`channel_presets.dart`), offered as a row above the
/// channel list. The website only applies them; saving, renaming and
/// deleting stay in the mobile app, whose manager is part of the phone
/// composer.
///
/// A set chooses channels only. Their settings stay as the page has them:
/// every post goes out public (owner decision 2026-12-15), and TikTok's
/// choices are never part of a set (TikTok's rules ask for them per clip).

/// A [WebComposerGateway] that can read the account's saved channel sets.
/// Kept apart from the gateway so a gateway without it simply shows none.
abstract interface class WebComposerChannelPresetSource {
  Future<ChannelPresetListResult> loadChannelPresets();
}

/// The accounts of [connections] that a set may choose: connected and not
/// waiting to be connected again.
ChannelPresetAccountSet webComposerPresetAccounts(
        int? setNumber, Iterable<SocialConnectionResult> connections) =>
    ChannelPresetAccountSet(setNumber: setNumber, accounts: {
      for (final connection in connections)
        if (connection.connected && !connection.needsReconnect)
          if (channelPresetPlatform(connection.platform) case final platform?)
            platform: connection.connectionId,
    });

/// The one quiet line after a set was applied, naming the channels of the
/// set that were left out and why; null when every channel was chosen, so a
/// set that worked adds no line.
String? webComposerChannelSetSkippedText(
    BuildContext context, String presetName, ChannelPresetPlan plan) {
  if (plan.skipped.isEmpty) return null;
  final language = postDeeLanguageCode(context);
  String platforms(ChannelPresetSkipReason reason) => [
        for (final platform in channelPresetPlatforms)
          if (plan.skipped[platform] == reason)
            platform.localizedLabel(language),
      ].join(', ');
  final notConnected = platforms(ChannelPresetSkipReason.notConnected);
  final accountGone = platforms(ChannelPresetSkipReason.accountUnavailable);
  final planLocked = platforms(ChannelPresetSkipReason.planLocked);
  return [
    if (plan.platforms.isEmpty)
      webComposerText(context, 'ยังใช้ช่องทางในชุด “{name}” ไม่ได้ตอนนี้', 'No channel in “{name}” can be used right now')
          .replaceAll('{name}', presetName),
    if (notConnected.isNotEmpty)
      webComposerText(context, 'ยังไม่ได้เชื่อม: {platforms}', 'Not connected: {platforms}')
          .replaceAll('{platforms}', notConnected),
    if (accountGone.isNotEmpty)
      webComposerText(context, 'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: {platforms}', 'Saved account no longer available: {platforms}')
          .replaceAll('{platforms}', accountGone),
    if (planLocked.isNotEmpty)
      webComposerText(context, 'ใช้ได้เมื่อสมัครแพ็กเกจ: {platforms}', 'Needs a paid plan: {platforms}')
          .replaceAll('{platforms}', planLocked),
  ].join('\n');
}

/// The row of saved sets at the top of the channel list: one chip per set,
/// drawn as chosen while the post uses exactly the channels it chooses, and
/// under them the quiet line of [webComposerChannelSetSkippedText]. The page
/// shows no row while the account has no sets.
class WebComposerChannelSetsRow extends StatelessWidget {
  const WebComposerChannelSetsRow({
    super.key,
    required this.presets,
    required this.enabled,
    required this.onApply,
    this.matchingPresetId,
    this.notice,
  });

  final List<ChannelPresetResult> presets;

  /// False while the page is busy; the chips then ignore taps.
  final bool enabled;
  final ValueChanged<ChannelPresetResult> onApply;
  final String? matchingPresetId;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final notice = this.notice;
    return Padding(
      key: const ValueKey('web-composer-channel-sets'),
      padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceMd,
          AppTheme.spaceLg, AppTheme.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(
            child: Text(
              webComposerText(context, 'ชุดช่องทางที่บันทึกไว้', 'Saved channel sets'),
              style: AppTheme.labelText.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: AppTheme.spaceSm),
          Wrap(
            spacing: AppTheme.spaceSm,
            runSpacing: AppTheme.spaceSm,
            children: [
              for (final preset in presets)
                PostDeePressFeedback(
                  child: ChoiceChip(
                    key: ValueKey('web-composer-channel-set-${preset.id}'),
                    // A member's own name, never translated.
                    label: Text(preset.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    selected: preset.id == matchingPresetId,
                    showCheckmark: false,
                    // 48 px to tap on every computer, as on phones.
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: enabled ? (_) => onApply(preset) : null,
                  ),
                ),
            ],
          ),
          if (notice != null) ...[
            const SizedBox(height: AppTheme.spaceXs),
            Semantics(
              liveRegion: true,
              child: PostDeeNotice(
                key: const ValueKey('web-composer-channel-set-notice'),
                subtle: true,
                color: AppTheme.warning,
                message: keepWordsTogether(notice),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Whether [selected] is exactly what [plan] chooses, once channels the
/// page cannot choose now ([choosable] false: unusable, or the clip does not
/// fit) are left out.
bool webComposerChannelSetMatches(
  ChannelPresetPlan plan,
  Set<SocialPlatform> selected, {
  required bool Function(SocialPlatform platform) choosable,
}) {
  final chosen = plan.platforms.where(choosable).toSet();
  return chosen.isNotEmpty &&
      chosen.length == selected.length &&
      chosen.containsAll(selected);
}
