import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_skeleton.dart';
import 'channel_presets.dart';

String _t(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// App copy with `{name}`-style values filled in after translation, so the
/// member's own preset names never pass through the translator.
String _filled(BuildContext context, String thai, String english,
    Map<String, String> values) {
  var text = _t(context, thai, english);
  for (final entry in values.entries) {
    text = text.replaceAll('{${entry.key}}', entry.value);
  }
  return text;
}

String _platformList(Iterable<SocialPlatform> platforms) =>
    platforms.map((platform) => platform.label).join(', ');

/// The reminder for a preset that sends TikTok as a Direct Post: TikTok's
/// rules leave who can view and interactions to each clip (2026-11-15).
String channelPresetTikTokChoicesLine(BuildContext context) => _t(
    context,
    'TikTok: เลือกใครดูได้และการโต้ตอบเองทุกคลิปตามกฎของ TikTok',
    "TikTok: choose who can view and interactions for every clip (TikTok's rules)");

/// The line shown after a preset was applied: what happened, why channels
/// were left out, and, when [tikTokChoicesPerClip], that TikTok's own
/// choices are still made for this clip.
String channelPresetAppliedMessage(
    BuildContext context, String presetName, ChannelPresetPlan plan,
    {bool tikTokChoicesPerClip = false}) {
  final parts = <String>[
    plan.platforms.isEmpty
        ? _filled(context, 'ยังใช้ช่องทางในชุด “{name}” ไม่ได้ตอนนี้',
            'No channel in “{name}” can be used right now', {'name': presetName})
        : _filled(context, 'ใช้ชุดช่องทาง “{name}” แล้ว', 'Channel set “{name}” applied',
            {'name': presetName}),
  ];
  List<SocialPlatform> left(ChannelPresetSkipReason reason) => [
        for (final platform in channelPresetPlatforms)
          if (plan.skipped[platform] == reason) platform,
      ];
  final notConnected = left(ChannelPresetSkipReason.notConnected);
  if (notConnected.isNotEmpty) {
    parts.add(_filled(context, 'ยังไม่ได้เชื่อม: {platforms}',
        'Not connected: {platforms}', {'platforms': _platformList(notConnected)}));
  }
  final accountGone = left(ChannelPresetSkipReason.accountUnavailable);
  if (accountGone.isNotEmpty) {
    parts.add(_filled(
        context,
        'บัญชีที่บันทึกไว้ใช้ไม่ได้แล้ว: {platforms}',
        'Saved account no longer available: {platforms}',
        {'platforms': _platformList(accountGone)}));
  }
  final planLocked = left(ChannelPresetSkipReason.planLocked);
  if (planLocked.isNotEmpty) {
    parts.add(_filled(context, 'ใช้ได้เมื่อสมัครแพ็กเกจ: {platforms}',
        'Needs a paid plan: {platforms}',
        {'platforms': _platformList(planLocked)}));
  }
  final tooLong = left(ChannelPresetSkipReason.videoTooLong);
  if (tooLong.isNotEmpty) {
    parts.add(_filled(context, 'คลิปยาวเกิน: {platforms}',
        'Video too long: {platforms}', {'platforms': _platformList(tooLong)}));
  }
  if (tikTokChoicesPerClip) parts.add(channelPresetTikTokChoicesLine(context));
  return parts.join(' · ');
}

/// The saved-sets row on the channels step: one chip per preset, a chip that
/// saves the current channels as a new preset, and a way to manage them.
class ChannelPresetBar extends StatelessWidget {
  const ChannelPresetBar({
    super.key,
    required this.presets,
    required this.limit,
    required this.loading,
    required this.failed,
    required this.enabled,
    required this.onApply,
    required this.onSave,
    required this.onManage,
    required this.onRetry,
    this.matchingPresetId,
    this.notice,
    this.noticeIsWarning = false,
  });

  final List<ChannelPresetResult> presets;
  final int limit;
  final bool loading;
  final bool failed;

  /// False while the form is busy; the chips then ignore taps.
  final bool enabled;
  final ValueChanged<ChannelPresetResult> onApply;
  final VoidCallback onSave;
  final VoidCallback onManage;
  final VoidCallback onRetry;

  /// The preset the post uses exactly right now, drawn as chosen.
  final String? matchingPresetId;
  final String? notice;
  final bool noticeIsWarning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final full = presets.length >= limit;
    final compact = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 9),
    );

    Widget chip({
      required Key key,
      required Widget label,
      required bool selected,
      required VoidCallback onTap,
      Widget? avatar,
    }) =>
        PostDeePressFeedback(
          child: ChoiceChip(
            key: key,
            avatar: avatar,
            label: label,
            selected: selected,
            showCheckmark: false,
            onSelected: enabled ? (_) => onTap() : null,
            labelStyle: TextStyle(
              color: selected ? AppTheme.accentCyanInk : colors.onSurface,
              fontSize: AppTheme.fontCaption,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
            backgroundColor: colors.surface,
            selectedColor: colors.surface,
          ),
        );

    final Widget body;
    if (loading && presets.isEmpty) {
      body = PostDeeSkeletonRegion(
        label: _t(context, 'กำลังโหลดชุดช่องทางที่บันทึกไว้',
            'Loading saved channel sets'),
        child: const Row(children: [
          PostDeeSkeleton(width: 88, height: 34, radius: AppTheme.radiusMd),
          SizedBox(width: 8),
          PostDeeSkeleton(width: 112, height: 34, radius: AppTheme.radiusMd),
        ]),
      );
    } else if (failed && presets.isEmpty) {
      body = Row(children: [
        Expanded(
          child: PostDeeBalancedWrap(child: Text(
            _t(context, 'โหลดชุดช่องทางที่บันทึกไว้ไม่สำเร็จ',
                "Couldn't load saved channel sets."),
            style: AppTheme.captionText,
          )),
        ),
        TextButton(
          key: const ValueKey('uploader-channel-presets-retry'),
          onPressed: onRetry,
          style: compact,
          child: PostDeeBalancedWrap(child: Text(_t(context, 'โหลดใหม่', 'Reload'))),
        ),
      ]);
    } else {
      body = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final preset in presets)
            chip(
              key: ValueKey('uploader-channel-preset-${preset.id}'),
              label: Text(preset.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              selected: preset.id == matchingPresetId,
              onTap: () => onApply(preset),
            ),
          if (!full)
            chip(
              key: const ValueKey('uploader-channel-preset-save'),
              avatar: Icon(Icons.add_rounded, size: 18, color: colors.primary),
              label: Text(_t(context, 'บันทึกชุดนี้', 'Save this set')),
              selected: false,
              onTap: onSave,
            ),
        ],
      );
    }

    return Column(
      key: const ValueKey('uploader-channel-presets'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: PostDeeBalancedWrap(child: Text(
              _t(context, 'ชุดช่องทางที่บันทึกไว้', 'Saved channel sets'),
              style: AppTheme.labelText
                  .copyWith(fontWeight: FontWeight.w700),
            )),
          ),
          if (presets.isNotEmpty)
            TextButton(
              key: const ValueKey('uploader-channel-presets-manage'),
              onPressed: enabled ? onManage : null,
              style: compact,
              child: PostDeeBalancedWrap(child: Text(_t(context, 'จัดการ', 'Manage'))),
            ),
        ]),
        const SizedBox(height: 6),
        body,
        if (!loading && !failed && presets.isEmpty) ...[
          const SizedBox(height: 6),
          PostDeeBalancedWrap(child: Text(
            _t(
                context,
                'บันทึกช่องทาง บัญชี และการตั้งค่าที่ใช้บ่อยไว้ แล้วกดเลือกครั้งเดียวในโพสต์ถัดไป',
                'Save the channels, accounts and settings you use often, then choose them in one tap next time.'),
            style: AppTheme.captionText,
          )),
        ],
        if (full) ...[
          const SizedBox(height: 6),
          PostDeeBalancedWrap(child: Text(
            _filled(
                context,
                'บันทึกได้สูงสุด {limit} ชุด ลบหรือบันทึกทับชุดเดิมได้ในจัดการ',
                'You can keep up to {limit} sets. Delete one or replace one in Manage.',
                {'limit': '$limit'}),
            style: AppTheme.captionText,
          )),
        ],
        if (notice case final message?) ...[
          const SizedBox(height: 8),
          PostDeeNotice(
            key: const ValueKey('uploader-channel-preset-notice'),
            message: message,
            subtle: !noticeIsWarning,
            icon: noticeIsWarning
                ? Icons.info_outline
                : Icons.check_circle_outline_rounded,
            color: noticeIsWarning ? AppTheme.warning : null,
          ),
        ],
      ],
    );
  }
}

/// Asks for a preset name. Returns the trimmed name, or null when cancelled.
Future<String?> showChannelPresetNameDialog(
  BuildContext context, {
  required String initialName,
  required String title,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) =>
          _ChannelPresetNameDialog(initialName: initialName, title: title),
    );

class _ChannelPresetNameDialog extends StatefulWidget {
  const _ChannelPresetNameDialog(
      {required this.initialName, required this.title});

  final String initialName;
  final String title;

  @override
  State<_ChannelPresetNameDialog> createState() =>
      _ChannelPresetNameDialogState();
}

class _ChannelPresetNameDialogState extends State<_ChannelPresetNameDialog> {
  late final _controller = TextEditingController(text: widget.initialName)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initialName.length);
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = normalizeChannelPresetName(_controller.text);
    if (name == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: PostDeeBalancedWrap(child: Text(widget.title)),
        content: TextField(
          key: const ValueKey('channel-preset-name-field'),
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_invalid) setState(() => _invalid = false);
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: _t(context, 'ชื่อชุด', 'Set name'),
            errorText: _invalid
                ? _filled(context, 'ใช้ชื่อยาว 1–{max} ตัวอักษร',
                    'Use 1–{max} characters.',
                    {'max': '$channelPresetNameMaxLength'})
                : null,
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('channel-preset-name-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            child: PostDeeBalancedWrap(child: Text(_t(context, 'ยกเลิก', 'Cancel'))),
          ),
          TextButton(
            key: const ValueKey('channel-preset-name-save'),
            onPressed: _submit,
            child: PostDeeBalancedWrap(child: Text(_t(context, 'บันทึก', 'Save'))),
          ),
        ],
      );
}

enum ChannelPresetAction { rename, replace, delete }

/// Lists the presets with rename, replace and delete. Returns the chosen
/// preset and action, or null when the sheet is closed.
Future<(ChannelPresetResult, ChannelPresetAction)?> showChannelPresetManager(
  BuildContext context, {
  required List<ChannelPresetResult> presets,
  required int limit,
  required bool canReplace,
}) =>
    showPostDeeSheet<(ChannelPresetResult, ChannelPresetAction)>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: const ValueKey('channel-preset-manager'),
          padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeSheetHeader(
                title: _t(sheetContext, 'ชุดช่องทางที่บันทึกไว้',
                    'Saved channel sets'),
                // An account that saved more sets before the limit fell
                // (5 to 3, 2026-11-15) sees its count, not "5 of 3".
                subtitle: presets.length > limit
                    ? _filled(sheetContext, '{count} ชุด',
                        '{count} channel sets', {'count': '${presets.length}'})
                    : _filled(sheetContext, '{count} จาก {limit} ชุด',
                        '{count} of {limit} channel sets', {
                        'count': '${presets.length}',
                        'limit': '$limit',
                      }),
                titleMaxLines: null,
                subtitleMaxLines: null,
                closeKey: const ValueKey('channel-preset-manager-close'),
              ),
              for (var index = 0; index < presets.length; index++) ...[
                if (index > 0)
                  Divider(
                      height: 1,
                      indent: AppTheme.spaceLg,
                      endIndent: AppTheme.spaceLg,
                      color: AppTheme.borderSoft),
                _ChannelPresetRow(
                  preset: presets[index],
                  canReplace: canReplace,
                  onAction: (action) =>
                      Navigator.of(sheetContext).pop((presets[index], action)),
                ),
              ],
            ],
          ),
        ),
      ),
    );

class _ChannelPresetRow extends StatelessWidget {
  const _ChannelPresetRow({
    required this.preset,
    required this.canReplace,
    required this.onAction,
  });

  final ChannelPresetResult preset;
  final bool canReplace;
  final ValueChanged<ChannelPresetAction> onAction;

  @override
  Widget build(BuildContext context) {
    final platforms = [
      for (final channel in preset.channels)
        if (channelPresetPlatform(channel.platform) case final platform?)
          platform,
    ];
    return Padding(
      key: ValueKey('channel-preset-row-${preset.id}'),
      padding: const EdgeInsetsDirectional.only(
          start: AppTheme.spaceLg,
          end: AppTheme.spaceSm,
          top: AppTheme.spaceSm,
          bottom: AppTheme.spaceSm),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PostDeeBalancedWrap(child: Text(preset.name, style: AppTheme.bodyStrong)),
              if (platforms.isNotEmpty)
                PostDeeBalancedWrap(child: Text(_platformList(platforms), style: AppTheme.captionText)),
            ],
          ),
        ),
        PopupMenuButton<ChannelPresetAction>(
          key: ValueKey('channel-preset-actions-${preset.id}'),
          tooltip: _filled(context, 'ตัวเลือกของ “{name}”',
              'Options for “{name}”', {'name': preset.name}),
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: onAction,
          itemBuilder: (menuContext) => [
            PopupMenuItem(
              key: const ValueKey('channel-preset-action-rename'),
              value: ChannelPresetAction.rename,
              child: Text(_t(menuContext, 'เปลี่ยนชื่อ', 'Rename')),
            ),
            if (canReplace)
              PopupMenuItem(
                key: const ValueKey('channel-preset-action-replace'),
                value: ChannelPresetAction.replace,
                child: Text(_t(menuContext, 'บันทึกทับด้วยช่องทางตอนนี้',
                    'Replace with current channels')),
              ),
            PopupMenuItem(
              key: const ValueKey('channel-preset-action-delete'),
              value: ChannelPresetAction.delete,
              child: Text(_t(menuContext, 'ลบ', 'Delete')),
            ),
          ],
        ),
      ]),
    );
  }
}
