import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_press_feedback.dart';
import '../uploader/channel_localizations.dart';
import '../uploader/platform_publish_settings.dart';
import '../uploader/platform_settings_scaffold.dart';
import '../uploader/threads_settings_panel.dart';

/// The longest YouTube Shorts title, in code points.
const webYouTubeTitleMaxLength = 100;

/// YouTube Shorts, Instagram Reels and Facebook Reels settings for one post
/// made on the website. The phone's sheet is private to the uploader and also
/// shows the cover; the website has no cover step, so this one keeps only the
/// publishing answers, with the same [PlatformPublishSettings] model, the same
/// defaults and the same wording.
///
/// Facebook always publishes on the Page: the website's publisher has no Page
/// draft, so that choice is not offered.
class WebPlatformSettingsSheet extends StatefulWidget {
  const WebPlatformSettingsSheet({
    super.key,
    required this.platform,
    required this.initialSettings,
    required this.caption,
    this.connection,
  }) : assert(platform != SocialPlatform.tiktok);

  final SocialPlatform platform;
  final PlatformPublishSettings initialSettings;

  /// The post's caption, which the automatic YouTube title comes from.
  final String caption;
  final SocialConnectionResult? connection;

  @override
  State<WebPlatformSettingsSheet> createState() =>
      _WebPlatformSettingsSheetState();
}

class _WebPlatformSettingsSheetState extends State<WebPlatformSettingsSheet> {
  late PlatformPublishSettings _settings;
  late final TextEditingController _title;
  late final String _suggestedTitle;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings
        .copyWith(facebookPublishMode: FacebookPublishMode.publish);
    // The automatic title: the one AI wrote with the caption, else the
    // caption's first line cut to 100 code points.
    _suggestedTitle = widget.initialSettings
        .copyWith(youtubeTitle: '')
        .resolvedForCaption(widget.caption)
        .youtubeTitle
        .trim();
    final typed = widget.initialSettings.youtubeTitle.trim();
    // The field starts with the title that would be sent today: the one the
    // seller typed, else the automatic one.
    _title =
        TextEditingController(text: typed.isEmpty ? _suggestedTitle : typed);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  /// A title equal to the suggestion stays automatic, so it keeps following
  /// later edits to the caption, as on the phone.
  PlatformPublishSettings get _current {
    final title = _title.text.trim();
    return _settings.copyWith(
        youtubeTitle: title == _suggestedTitle ? '' : title);
  }

  String? get _titleError {
    final title = _title.text.trim();
    if (title.runes.length > webYouTubeTitleMaxLength ||
        title.contains('<') ||
        title.contains('>')) {
      return 'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >';
    }
    return null;
  }

  String get _displayName {
    final connection = widget.connection;
    if (connection == null) return '';
    final name = connection.displayName?.trim() ?? '';
    return name.isNotEmpty ? name : connection.externalAccountId?.trim() ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    final resolved = current.resolvedForCaption(widget.caption);
    final youtube = widget.platform == SocialPlatform.youtubeShorts;
    final validation =
        youtube ? _titleError ?? resolved.youtubeValidationMessage : null;
    final canSave = validation == null && resolved.canSubmit(widget.platform);
    return PlatformSettingsScaffold(
      platform: widget.platform,
      displayName: _displayName,
      validationMessage: validation,
      onSave: canSave ? () => Navigator.of(context).pop(current) : null,
      child: switch (widget.platform) {
        SocialPlatform.youtubeShorts => _youtube(context, current),
        SocialPlatform.instagramReels => _instagram(context, current),
        SocialPlatform.threads => ThreadsSettingsPanel(
            keyPrefix: 'web-composer-threads',
            caption: current.effectiveCaption(widget.platform, widget.caption),
            topicTag: current.threadsTopicTag,
            onTopicChanged: (topic) => setState(() =>
                _settings = _settings.copyWith(threadsTopicTag: topic))),
        _ => _facebook(context, current),
      },
    );
  }

  Widget _youtube(BuildContext context, PlatformPublishSettings current) {
    final quiet =
        TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textMuted);
    final titleLength = _title.text.trim().runes.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PlatformSettingsSection(
          title: 'ข้อมูลวิดีโอ',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              key: const ValueKey('web-composer-youtube-title'),
              controller: _title,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText:
                    localizeChannelMessage(context, 'ชื่อวิดีโอ YouTube'),
                // An empty field falls back to the caption's title.
                helper: ChannelText(
                    titleLength == 0
                        ? 'เว้นว่างเพื่อใช้ชื่อจากแคปชั่น'
                        : 'ชื่อที่จะปรากฏบน YouTube Shorts',
                    style: quiet),
                counterText: '$titleLength/$webYouTubeTitleMaxLength',
                error: _titleError == null
                    ? null
                    : ChannelText(_titleError!,
                        key:
                            const ValueKey('web-composer-youtube-title-error')),
              ),
            ),
            const SizedBox(height: AppTheme.spaceSm),
            const ChannelText('แคปชั่นฉบับเต็มและแฮชแท็กจะใช้เป็นคำอธิบาย'),
            const SizedBox(height: AppTheme.spaceMd),
            DropdownButtonFormField<YouTubeVisibility>(
              isExpanded: true,
              key: const ValueKey('web-composer-youtube-visibility'),
              initialValue: current.youtubeVisibility,
              decoration: InputDecoration(
                  labelText: localizeChannelMessage(context, 'ใครดูได้')),
              items: const [
                DropdownMenuItem(
                    value: YouTubeVisibility.private,
                    child: ChannelText('ส่วนตัว (Private)')),
                DropdownMenuItem(
                    value: YouTubeVisibility.unlisted,
                    child: ChannelText('ไม่เป็นสาธารณะ (Unlisted)')),
                DropdownMenuItem(
                    value: YouTubeVisibility.public,
                    child: ChannelText('สาธารณะ (Public)')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() =>
                    _settings = _settings.copyWith(youtubeVisibility: value));
              },
            ),
            if (current.youtubeVisibility != YouTubeVisibility.private) ...[
              const SizedBox(height: AppTheme.spaceSm),
              ChannelText(
                  'การมองเห็นจริงขึ้นอยู่กับสถานะวิดีโอและบัญชี YouTube '
                  'กรุณาตรวจผลหลังเผยแพร่',
                  style: quiet),
            ],
          ])),
      const SizedBox(height: AppTheme.spaceMd),
      PlatformSettingsSection(
          title: 'ผู้ชมและเนื้อหา',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            WebBinaryChoice(
              title: 'วิดีโอนี้ทำมาเพื่อเด็กหรือไม่?',
              value: current.youtubeMadeForKids,
              keyPrefix: 'web-composer-youtube-made-for-kids',
              onChanged: (value) => setState(() =>
                  _settings = _settings.copyWith(youtubeMadeForKids: value)),
            ),
            ChannelText(
                'พิจารณาว่าเด็กเป็นกลุ่มผู้ชมเป้าหมาย ไม่ใช่เพียงเด็กดูได้',
                style: quiet),
            const SizedBox(height: AppTheme.spaceLg),
            WebBinaryChoice(
              title: 'คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?',
              value: current.youtubeContainsSyntheticMedia,
              keyPrefix: 'web-composer-youtube-synthetic',
              onChanged: (value) => setState(() => _settings =
                  _settings.copyWith(youtubeContainsSyntheticMedia: value)),
            ),
            ChannelText(
                'หมายถึงภาพหรือเสียงที่ AI สร้างหรือดัดแปลงให้ดูเหมือนจริง '
                'ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ',
                style: quiet),
          ])),
    ]);
  }

  Widget _instagram(BuildContext context, PlatformPublishSettings current) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PlatformSettingsSection(
            title: 'การเผยแพร่ Reels',
            description: 'โพสต์ไปยังบัญชีที่แสดงด้านบน · ตั้งให้เป็นส่วนตัวเฉพาะคลิปนี้ไม่ได้ '
                'คนที่เห็นบัญชีนี้จะเห็นคลิป',
            child: SwitchListTile(
              key: const ValueKey('web-composer-instagram-share-to-feed'),
              contentPadding: EdgeInsets.zero,
              value: current.instagramShareToFeed,
              onChanged: (value) => setState(() =>
                  _settings = _settings.copyWith(instagramShareToFeed: value)),
              title: const ChannelText('แชร์ Reels ไปยังฟีด'),
              subtitle: const ChannelText('ปิดเพื่อแสดงเฉพาะใน Reels'),
            )),
        const SizedBox(height: AppTheme.spaceMd),
        _aiDeclaration(current),
      ]);

  Widget _facebook(BuildContext context, PlatformPublishSettings current) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PlatformSettingsSection(
          title: 'วิธีเผยแพร่บนเพจ',
          description: 'ส่งเป็น Facebook Reels ไปยังเพจที่แสดงด้านบน',
          child: Row(children: [
            Icon(Icons.check_circle_rounded,
                size: 18, color: AppTheme.accentCyanInk),
            const SizedBox(width: AppTheme.spaceSm),
            const Expanded(
                child: ChannelText('เผยแพร่บนเพจ',
                    key: ValueKey('web-composer-facebook-publish'))),
          ]),
        ),
        const SizedBox(height: AppTheme.spaceMd),
        _aiDeclaration(current),
      ]);

  Widget _aiDeclaration(PlatformPublishSettings current) {
    final instagram = widget.platform == SocialPlatform.instagramReels;
    final value = instagram
        ? current.instagramIsAiGenerated
        : current.facebookIsAiGenerated;
    final prefix = instagram ? 'instagram' : 'facebook';
    void change(bool? next) => setState(() => _settings = instagram
        ? _settings.copyWith(instagramIsAiGenerated: next)
        : _settings.copyWith(facebookIsAiGenerated: next));
    return PlatformSettingsSection(
      title: 'การเปิดเผยเนื้อหา AI',
      description: 'หมายถึงภาพหรือเสียงในวิดีโอที่สร้างด้วย AI '
          'ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        WebBinaryChoice(
          title: 'วิดีโอนี้มีภาพหรือเสียงที่สร้างด้วย AI หรือไม่?',
          value: value,
          keyPrefix: 'web-composer-$prefix-ai',
          onChanged: change,
        ),
        const SizedBox(height: AppTheme.spaceSm),
        if (value == null)
          ChannelText('ยังไม่ระบุ (ไม่บังคับ)',
              style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  color: AppTheme.textSecondary))
        else
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                  key: ValueKey('web-composer-$prefix-ai-clear'),
                  onPressed: () => change(null),
                  child: const ChannelText('ล้างคำตอบ'))),
      ]),
    );
  }
}

/// A yes / no question answered with two choice buttons. Keys are
/// `'$keyPrefix-yes'` and `'$keyPrefix-no'`.
class WebBinaryChoice extends StatelessWidget {
  const WebBinaryChoice({
    super.key,
    required this.title,
    required this.value,
    required this.keyPrefix,
    required this.onChanged,
  });

  /// Thai app copy, shown through [ChannelText].
  final String title;
  final bool? value;
  final String keyPrefix;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChannelText(title, style: AppTheme.bodyStrong),
          const SizedBox(height: AppTheme.spaceSm),
          Row(children: [
            Expanded(
                child: _choice('ใช่', value == true, () => onChanged(true),
                    ValueKey('$keyPrefix-yes'))),
            const SizedBox(width: AppTheme.spaceSm),
            Expanded(
                child: _choice('ไม่ใช่', value == false, () => onChanged(false),
                    ValueKey('$keyPrefix-no'))),
          ]),
        ],
      );

  Widget _choice(
          String label, bool selected, VoidCallback onPressed, Key key) =>
      Semantics(
        selected: selected,
        child: PostDeePressFeedback(
          child: OutlinedButton(
            key: key,
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              backgroundColor: selected ? AppTheme.mint : null,
              side: BorderSide(
                  color: selected ? AppTheme.selectedOutline : AppTheme.border),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceMd),
            ),
            child: Row(children: [
              Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 18),
              const SizedBox(width: AppTheme.spaceSm),
              Flexible(child: ChannelText(label)),
            ]),
          ),
        ),
      );
}
