import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import 'first_comment_targets.dart';
import 'platform_publish_settings.dart';

// First comment and note to self for reminder channels (2026-12-17).
//
// A reminder post (Instagram personal, a Facebook profile or group) is
// posted by hand, so the seller may write two optional texts with it: the
// first comment to paste under the post, and a private note of what to do
// in the app (which song, what text on the clip). Both belong to the whole
// post and go to every reminder channel of it. Since round 2 the first
// comment also goes to an automatic Instagram or Facebook channel whose
// connection says PostDee posts it ([FirstCommentTargets]), and since
// round 3 to TikTok, YouTube Shorts and Threads, whose shorter limits set
// the field's; the note never does. They live in [PlatformPublishSettings]
// so drafts keep them and the send carries them.

/// Stops input past [maxLength] UTF-16 code units (Dart `String.length`),
/// the way the API counts. Flutter's own length limit counts characters as
/// the eye sees them, which lets Thai text past the server's limit.
///
/// Typing at the limit keeps the old text. A paste that would go past it
/// keeps only the start of what was pasted, so the text after the cursor
/// stays. A character made of two code units is never cut in half.
///
/// A text already longer than the limit (the limit fell after it was
/// written, as when TikTok starts taking the first comment) is kept: it may
/// get shorter but never longer, and the field says it is too long.
class ReminderTextLengthFormatter extends TextInputFormatter {
  const ReminderTextLengthFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    final previous = oldValue.text;
    final maxLength = math.max(this.maxLength, previous.length);
    if (text.length <= maxLength) return newValue;
    // The changed part sits between the start and the end both share.
    final shortest = math.min(previous.length, text.length);
    var start = 0;
    while (start < shortest &&
        previous.codeUnitAt(start) == text.codeUnitAt(start)) {
      start++;
    }
    var end = 0;
    while (end < shortest - start &&
        previous.codeUnitAt(previous.length - 1 - end) ==
            text.codeUnitAt(text.length - 1 - end)) {
      end++;
    }
    // Keep whole characters on both sides of the change.
    if (start > 0 && _isHighSurrogate(text.codeUnitAt(start - 1))) start--;
    if (end > 0 && _isLowSurrogate(text.codeUnitAt(text.length - end))) end--;
    final changeEnd = text.length - end;
    final keep = (changeEnd - start) - (text.length - maxLength);
    if (keep < 0) {
      // Only a text set without this formatter gets here; cut it at the
      // limit.
      var cut = maxLength;
      if (cut > 0 && _isHighSurrogate(text.codeUnitAt(cut - 1))) cut--;
      return TextEditingValue(
          text: text.substring(0, cut),
          selection: TextSelection.collapsed(offset: cut));
    }
    // Typing into a full field keeps nothing of what was typed.
    var cut = start + keep;
    if (cut > start && _isHighSurrogate(text.codeUnitAt(cut - 1))) cut--;
    return TextEditingValue(
        text: text.substring(0, cut) + text.substring(changeEnd),
        selection: TextSelection.collapsed(offset: cut));
  }
}

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// The two optional texts of a post, as the caption step and the website's
/// create-post page show them: "คอมเมนต์แรก" and "โน้ตถึงตัวเอง", each with
/// a hint, a line on what it is for and an `n/limit` counter. [targets] says
/// which chosen channels take the comment: the card is titled for reminder
/// channels only when they alone take it, the line under the comment says
/// who posts it, and the note shows only with a reminder channel.
/// [automaticPlatforms] sets the comment's limit (TikTok 150, Threads 500,
/// else [firstCommentMaxLength]), says when the comment is longer than it,
/// and adds TikTok's timing note.
///
/// The parent owns the values; this widget keeps its own text controllers
/// in step with them, so a draft opened later shows its own texts.
class ReminderPostTextsCard extends StatefulWidget {
  const ReminderPostTextsCard({
    super.key,
    required this.firstComment,
    required this.note,
    required this.onFirstCommentChanged,
    required this.onNoteChanged,
    this.readOnly = false,
    this.showTitle = true,
    this.targets = FirstCommentTargets.reminder,
    this.automaticPlatforms = const {},
    this.keyPrefix = 'reminder-post-texts',
  });

  final String firstComment;
  final String note;
  final ValueChanged<String> onFirstCommentChanged;
  final ValueChanged<String> onNoteChanged;
  final bool readOnly;

  /// False where the page already names the section above the card (the
  /// website's section header). The title shows only for
  /// [FirstCommentTargets.reminder] anyway.
  final bool showTitle;

  /// The kinds of chosen channel that take the first comment.
  final FirstCommentTargets targets;

  /// The chosen automatic channels that take the first comment
  /// ([automaticFirstCommentPlatforms]).
  final Set<SocialPlatform> automaticPlatforms;

  /// Starts each field's and counter's key: `<prefix>-first-comment`,
  /// `<prefix>-note`, `<prefix>-first-comment-counter`, `<prefix>-note-counter`,
  /// and `<prefix>-first-comment-limit` and `<prefix>-first-comment-tiktok`
  /// for the lines on a too-long comment and on TikTok's timing.
  final String keyPrefix;

  @override
  State<ReminderPostTextsCard> createState() => _ReminderPostTextsCardState();
}

class _ReminderPostTextsCardState extends State<ReminderPostTextsCard> {
  late final _firstComment = TextEditingController(text: widget.firstComment);
  late final _note = TextEditingController(text: widget.note);

  @override
  void didUpdateWidget(covariant ReminderPostTextsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow(_firstComment, widget.firstComment);
    _follow(_note, widget.note);
  }

  /// A value from elsewhere (a draft opened, the form cleared) replaces the
  /// field's text; the seller's own typing already matches it.
  void _follow(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
        text: value, selection: TextSelection.collapsed(offset: value.length));
  }

  @override
  void dispose() {
    _firstComment.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PostDeeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showTitle &&
                widget.targets == FirstCommentTargets.reminder) ...[
              Semantics(
                header: true,
                child: PostDeeBalancedWrap(
                    child: Text(
                        postDeeText(context, 'สำหรับช่องทางแจ้งเตือน',
                            'For reminder channels'),
                        style: AppTheme.bodyStrong)),
              ),
              const SizedBox(height: AppTheme.spaceMd),
            ],
            _ReminderTextField(
              fieldKey: ValueKey('${widget.keyPrefix}-first-comment'),
              counterKey: ValueKey('${widget.keyPrefix}-first-comment-counter'),
              controller: _firstComment,
              readOnly: widget.readOnly,
              maxLength: firstCommentMaxLengthFor(widget.automaticPlatforms),
              label: postDeeText(context, 'คอมเมนต์แรก', 'First comment'),
              hint: postDeeText(
                  context,
                  'ไม่บังคับ เช่น ราคา ช่องทางติดต่อ หรือลิงก์ร้าน',
                  'Optional, for example a price, a contact or a shop link'),
              helper: switch (widget.targets) {
                FirstCommentTargets.reminder => postDeeText(
                    context,
                    'หลังโพสต์เสร็จ คัดลอกคอมเมนต์นี้ไปวางใต้โพสต์ได้',
                    'After you post, you can copy this comment and paste it under your post.'),
                FirstCommentTargets.automatic => postDeeText(
                    context,
                    'PostDee คอมเมนต์ให้เองทันทีหลังโพสต์ขึ้น',
                    'PostDee posts this comment for you right after the post goes up.'),
                FirstCommentTargets.both => postDeeText(
                    context,
                    'ช่องทางอัตโนมัติ PostDee คอมเมนต์ให้เอง ส่วนช่องทางแจ้งเตือน คัดลอกไปวางเองหลังโพสต์',
                    'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.'),
              },
              note: widget.automaticPlatforms.contains(SocialPlatform.tiktok)
                  ? (
                      ValueKey('${widget.keyPrefix}-first-comment-tiktok'),
                      postDeeText(
                          context,
                          'บน TikTok คอมเมนต์จะขึ้นหลัง TikTok ตรวจคลิปเสร็จ อาจใช้เวลาหลายนาทีถึงหลายชั่วโมง',
                          'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.')
                    )
                  : null,
              tooLong: (text) => switch (
                  firstCommentTooLongFor(text, widget.automaticPlatforms)) {
                final platform? => (
                    ValueKey('${widget.keyPrefix}-first-comment-limit'),
                    firstCommentTooLongText(context, platform)
                  ),
                null => null,
              },
              onChanged: widget.onFirstCommentChanged,
            ),
            if (widget.targets.takesNote) ...[
              const SizedBox(height: AppTheme.spaceLg),
              _ReminderTextField(
                fieldKey: ValueKey('${widget.keyPrefix}-note'),
                counterKey: ValueKey('${widget.keyPrefix}-note-counter'),
                controller: _note,
                readOnly: widget.readOnly,
                maxLength: reminderNoteMaxLength,
                label: postDeeText(context, 'โน้ตถึงตัวเอง', 'Note to self'),
                hint: postDeeText(
                    context,
                    'ไม่บังคับ เช่น จะใช้เพลงไหน หรือใส่ข้อความอะไรบนคลิป',
                    'Optional, for example which song to use or what text to put on the clip'),
                helper: postDeeText(context, 'โน้ตนี้เห็นแค่คุณ ไม่ถูกโพสต์ออกไป',
                    'Only you see this note. It is never posted.'),
                onChanged: widget.onNoteChanged,
              ),
            ],
          ],
        ),
      );
}

/// A line under a field, with the key tests find it by.
typedef _KeyedLine = (Key, String);

class _ReminderTextField extends StatelessWidget {
  const _ReminderTextField({
    required this.fieldKey,
    required this.counterKey,
    required this.controller,
    required this.readOnly,
    required this.maxLength,
    required this.label,
    required this.hint,
    required this.helper,
    required this.onChanged,
    this.note,
    this.tooLong,
  });

  final Key fieldKey;
  final Key counterKey;
  final TextEditingController controller;
  final bool readOnly;
  final int maxLength;
  final String label;
  final String hint;
  final String helper;
  final ValueChanged<String> onChanged;

  /// A second line under [helper].
  final _KeyedLine? note;

  /// The line that says the text is too long, shown in place of the helper
  /// while it is; null while the text fits.
  final _KeyedLine? Function(String text)? tooLong;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final error = tooLong?.call(value.text);
          return TextField(
            key: fieldKey,
            controller: controller,
            readOnly: readOnly,
            minLines: 2,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            inputFormatters: [ReminderTextLengthFormatter(maxLength)],
            onChanged: onChanged,
            decoration: InputDecoration(
              labelText: label,
              hintText: keepWordsTogether(hint),
              hintMaxLines: 3,
              helper: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  PostDeeBalancedWrap(
                      child: Text(keepWordsTogether(helper),
                          style: AppTheme.captionText)),
                  if (note case (final key, final text)) ...[
                    const SizedBox(height: AppTheme.spaceXs),
                    PostDeeBalancedWrap(
                        child: Text(keepWordsTogether(text),
                            key: key, style: AppTheme.captionText)),
                  ],
                ],
              ),
              error: switch (error) {
                (final key, final text) => Semantics(
                    liveRegion: true,
                    child: PostDeeBalancedWrap(
                        child: Text(keepWordsTogether(text),
                            key: key,
                            style: AppTheme.captionText.copyWith(
                                color: Theme.of(context).colorScheme.error))),
                  ),
                null => null,
              },
              counter: Text('${value.text.length}/$maxLength',
                  key: counterKey, style: AppTheme.captionText),
            ),
          );
        },
      );
}

/// Why the first comment is too long for [platform] (TikTok or Threads), in
/// the interface language: under the field, and on the website's post
/// button.
String firstCommentTooLongText(BuildContext context, SocialPlatform platform) =>
    platform == SocialPlatform.tiktok
        ? postDeeText(context, tikTokFirstCommentTooLongMessage,
            tikTokFirstCommentTooLongEnglishMessage)
        : postDeeText(context, threadsFirstCommentTooLongMessage,
            threadsFirstCommentTooLongEnglishMessage);

/// Review's lines for the two texts of a post: once for the post, under its
/// channels, only for the texts that were written and that go somewhere.
/// Titled for reminder channels only when they alone take the comment; the
/// note only with a reminder channel ([targets]). Nothing when no text does.
class ReminderPostTextsSummary extends StatelessWidget {
  const ReminderPostTextsSummary({
    super.key,
    required this.firstComment,
    required this.note,
    this.targets = FirstCommentTargets.reminder,
  });

  final String firstComment;
  final String note;

  /// The kinds of chosen channel that take the first comment.
  final FirstCommentTargets targets;

  @override
  Widget build(BuildContext context) {
    final comment = firstComment.trim();
    final ownNote = targets.takesNote ? note.trim() : '';
    if (comment.isEmpty && ownNote.isEmpty) return const SizedBox.shrink();
    final titled = targets == FirstCommentTargets.reminder;
    final labelStyle = TextStyle(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w700,
      color: AppTheme.textMuted,
    );
    final textStyle = TextStyle(
      fontSize: AppTheme.fontLabel,
      height: 1.5,
      color: AppTheme.textPrimary,
    );
    Widget entry(String label, String text, String key) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: 2),
            // The seller's own text, a few lines at most.
            Text(text,
                key: ValueKey(key),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: textStyle),
          ],
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titled)
            PostDeeBalancedWrap(
                child: Text(
                    postDeeText(context, 'สำหรับช่องทางแจ้งเตือน',
                        'For reminder channels'),
                    style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ))),
          if (comment.isNotEmpty) ...[
            if (titled) const SizedBox(height: AppTheme.spaceSm),
            entry(postDeeText(context, 'คอมเมนต์แรก', 'First comment'), comment,
                'publish-review-reminder-first-comment'),
          ],
          if (ownNote.isNotEmpty) ...[
            if (titled || comment.isNotEmpty)
              const SizedBox(height: AppTheme.spaceSm),
            entry(postDeeText(context, 'โน้ตถึงตัวเอง', 'Note to self'),
                ownNote, 'publish-review-reminder-note'),
          ],
        ],
      ),
    );
  }
}
