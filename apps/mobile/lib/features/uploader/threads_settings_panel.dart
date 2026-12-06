import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'channel_localizations.dart';
import 'platform_settings_scaffold.dart';
import 'threads_topic.dart';

/// Threads' channel settings (2026-12-01): one optional topic, filled from
/// the first hashtag of the Threads caption until the member types one, and
/// a note that Threads picks the cover itself. Used by the phone's channel
/// sheet and the website's.
class ThreadsSettingsPanel extends StatefulWidget {
  const ThreadsSettingsPanel({
    super.key,
    required this.caption,
    required this.topicTag,
    required this.onTopicChanged,
    this.keyPrefix = 'uploader-threads',
  });

  /// The caption Threads gets (its own caption, else the shared one).
  final String caption;

  /// The typed topic, or null while it follows the caption.
  final String? topicTag;

  /// Receives the cleaned topic ([cleanThreadsTopic]) for every edit; empty
  /// means no topic.
  final ValueChanged<String> onTopicChanged;

  final String keyPrefix;

  @override
  State<ThreadsSettingsPanel> createState() => _ThreadsSettingsPanelState();
}

class _ThreadsSettingsPanelState extends State<ThreadsSettingsPanel> {
  late final TextEditingController _topic = TextEditingController(
      text: widget.topicTag ?? threadsTopicSuggestion(widget.caption));
  late bool _followsCaption = widget.topicTag == null;

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  String _text(String thai, String english) =>
      channelText(context, thai, english);

  @override
  Widget build(BuildContext context) {
    final quiet =
        TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textMuted);
    final length = cleanThreadsTopic(_topic.text).runes.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PlatformSettingsSection(
        title: _text('หัวข้อ Threads', 'Threads topic'),
        description: _text(
            'ไม่บังคับ · ใส่ได้ 1 หัวข้อ ไม่ต้องมี # และห้ามมี . หรือ & · แก้หลังโพสต์ไม่ได้',
            'Optional · One topic, without # and without . or & · It cannot be changed after posting'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: ValueKey('${widget.keyPrefix}-topic'),
            controller: _topic,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              // Threads refuses periods and ampersands in a topic.
              FilteringTextInputFormatter.deny(RegExp(r'[.&]')),
            ],
            decoration: InputDecoration(
              labelText: _text('หัวข้อ', 'Topic'),
              hintText: _text('เช่น ร้านเสื้อผ้า', 'For example, fashion'),
              prefixText: '#',
            ),
            onChanged: (text) {
              setState(() => _followsCaption = false);
              widget.onTopicChanged(cleanThreadsTopic(text));
            },
          ),
          const SizedBox(height: 6),
          PostDeeBalancedWrap(child: Text(
            _followsCaption && _topic.text.isNotEmpty
                ? _text('ใช้แฮชแท็กแรกของแคปชั่น · $length/$threadsTopicMaxLength',
                    "From the caption's first hashtag · $length/$threadsTopicMaxLength")
                : '$length/$threadsTopicMaxLength',
            key: ValueKey('${widget.keyPrefix}-topic-note'),
            style: quiet,
          )),
        ]),
      ),
      const SizedBox(height: 12),
      PlatformSettingsSection(
        title: _text('หน้าปก', 'Cover'),
        description: _text(
            'Threads เลือกหน้าปกจากคลิปเอง', 'Threads picks the cover from the video'),
        child: Text(
            _text('คลิปยาวได้ไม่เกิน 5 นาที · แคปชั่นไม่เกิน 500 ตัวอักษร',
                'Videos up to 5 minutes · Captions up to 500 characters'),
            key: ValueKey('${widget.keyPrefix}-limits'),
            style: quiet),
      ),
    ]);
  }
}
