import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/localization/postdee_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import 'postdee_card.dart';
import 'postdee_line_breaks.dart';
import 'postdee_press_feedback.dart';

typedef TikTokDraftUrlLauncher = Future<bool> Function(Uri uri);

/// A draft receipt is actionable only after TikTok confirms its delivery.
bool hasConfirmedTikTokDraft(Iterable<PostPlatformResult> results) =>
    results.any((result) =>
        result.platform.trim().toUpperCase() == 'TIKTOK' &&
        result.status.trim().toUpperCase() == 'PUBLISHED' &&
        result.deliveryOutcome?.trim().toUpperCase() == 'DRAFT');

/// TikTok's upload flow requires the creator to continue from an inbox
/// notification: https://developers.tiktok.com/docs/en/content-posting-api-get-started-upload-content
/// This opens the public homepage, never a provider-supplied URL or publish API.
class TikTokDraftNextStepCard extends StatefulWidget {
  const TikTokDraftNextStepCard(
      {super.key,
      this.launchTikTokUrl,
      this.languageCode = 'th',
      this.caption,
      this.copyCaption});

  final TikTokDraftUrlLauncher? launchTikTokUrl;
  final String languageCode;

  /// The caption this post sends to TikTok. A draft may arrive without it, so
  /// the card offers to copy it for pasting in TikTok. Blank shows no button.
  final String? caption;

  /// Puts [caption] on the clipboard; tests replace the system clipboard.
  final Future<void> Function(String text)? copyCaption;

  @override
  State<TikTokDraftNextStepCard> createState() =>
      _TikTokDraftNextStepCardState();
}

class _TikTokDraftNextStepCardState extends State<TikTokDraftNextStepCard> {
  bool _opening = false;
  bool _openFailed = false;
  bool _captionCopied = false;
  bool _copyFailed = false;

  String _text(String thai, String english) =>
      postDeeTextForLocale(widget.languageCode, thai, english);

  Future<void> _openTikTok() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _openFailed = false;
    });
    var opened = false;
    try {
      final uri = Uri.parse('https://www.tiktok.com/');
      opened = await (widget.launchTikTokUrl ??
          (uri) => launchUrl(uri, mode: LaunchMode.externalApplication))(uri);
    } on Object {
      // Keep the next step available even when no external opener is installed.
    }
    if (!mounted) return;
    setState(() {
      _opening = false;
      _openFailed = !opened;
    });
  }

  Future<void> _copyCaption(String caption) async {
    var copied = false;
    try {
      await (widget.copyCaption ??
          (text) => Clipboard.setData(ClipboardData(text: text)))(caption);
      copied = true;
    } on Object {
      // A clipboard the phone refuses leaves the caption on the post page.
    }
    if (!mounted) return;
    setState(() {
      _captionCopied = copied;
      _copyFailed = !copied;
    });
  }

  @override
  Widget build(BuildContext context) {
    final caption = widget.caption?.trim() ?? '';
    return PostDeeCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeBalancedWrap(child: Text(_text('เผยแพร่ต่อใน TikTok', 'Finish posting in TikTok'),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700, color: AppTheme.textPrimary))),
            const SizedBox(height: 8),
            PostDeeBalancedWrap(child: Text(
              _text(
                  'คลิปอยู่ใน TikTok เป็นร่างแล้ว แต่ยังไม่มีใครเห็น '
                      'เปิดแอป TikTok ด้วยบัญชีที่เชื่อมต่อ ไปที่ Inbox แล้วแตะการแจ้งเตือน '
                      'เพื่อตรวจ แก้ไข และกดโพสต์เอง',
                  'Your video is in TikTok as a draft. Nobody can see it yet. '
                      'Open the TikTok app with your connected account, go to Inbox, '
                      'and tap the notification to review, edit and post it yourself.'),
              style: TextStyle(
                  fontSize: AppTheme.fontLabel, height: 1.5, color: AppTheme.textSecondary),
            )),
            const SizedBox(height: 10),
            if (caption.isNotEmpty) ...[
              PostDeePressFeedback(child: OutlinedButton.icon(
                key: const ValueKey('tiktok-draft-copy-caption'),
                onPressed: () => _copyCaption(caption),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: PostDeeBalancedWrap(child: Text(_captionCopied
                    ? _text('คัดลอกแคปชั่นแล้ว', 'Caption copied')
                    : _text('คัดลอกแคปชั่น', 'Copy caption'))),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
              )),
              const SizedBox(height: 6),
              PostDeeBalancedWrap(child: Text(
                _copyFailed
                    ? _text('คัดลอกไม่สำเร็จ กดค้างที่แคปชั่นในหน้าโพสต์เพื่อคัดลอกเอง',
                        'Could not copy. Press and hold the caption on the post page to copy it yourself.')
                    : _text('ร่างใน TikTok อาจไม่มีแคปชั่น คัดลอกไว้แล้ววางตอนโพสต์ใน TikTok',
                        'The TikTok draft may not include your caption. Copy it, then paste it when you post in TikTok.'),
                key: const ValueKey('tiktok-draft-copy-caption-hint'),
                style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    height: 1.4,
                    color: _copyFailed
                        ? Theme.of(context).colorScheme.error
                        : AppTheme.textMuted),
              )),
              const SizedBox(height: 10),
            ],
            PostDeePressFeedback(child: OutlinedButton.icon(
              key: const ValueKey('tiktok-draft-open'),
              onPressed: _opening ? null : _openTikTok,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: PostDeeBalancedWrap(child: Text(_opening
                  ? _text('กำลังเปิด TikTok...', 'Opening TikTok...')
                  : _text('เปิด TikTok', 'Open TikTok'))),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
            )),
            const SizedBox(height: 6),
            PostDeeBalancedWrap(child: Text(
              _text(
                  'ถ้าปุ่มนี้เปิดเป็นเว็บไซต์ ให้เปิดแอป TikTok เอง · '
                      'ปุ่มนี้ไม่ส่งคลิปซ้ำ',
                  'If this opens a website, open the TikTok app yourself. '
                      'It does not send your video again.'),
              style: TextStyle(
                  fontSize: AppTheme.fontCaption, height: 1.4, color: AppTheme.textMuted),
            )),
            if (_openFailed) ...[
              const SizedBox(height: 8),
              PostDeeBalancedWrap(child: Text(
                _text(
                    'เปิด TikTok ไม่สำเร็จ กรุณาเปิดแอป TikTok ด้วยตนเอง แล้วตรวจ Inbox',
                    'Could not open TikTok. Open the TikTok app yourself '
                        'and check Inbox.'),
                key: const ValueKey('tiktok-draft-open-error'),
                style: TextStyle(
                    color: Theme.of(context).colorScheme.error, height: 1.4),
              )),
            ],
          ],
        ),
      );
  }
}
