import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import 'platform_publish_settings.dart';

// First comment and note to self for reminder channels (2026-12-17).
//
// A reminder post (Instagram personal, a Facebook profile or group) is
// posted by hand, so the seller may write two optional texts with it: the
// first comment to paste under the post, and a private note of what to do
// in the app (which song, what text on the clip). Both belong to the whole
// post and go to every reminder channel of it; automatic channels never get
// them. They live in [PlatformPublishSettings] so drafts keep them and the
// send carries them.

/// Stops input past [maxLength] UTF-16 code units (Dart `String.length`),
/// the way the API counts. Flutter's own length limit counts characters as
/// the eye sees them, which lets Thai text past the server's limit.
///
/// Typing at the limit keeps the old text. A paste that would go past it
/// keeps only the start of what was pasted, so the text after the cursor
/// stays. A character made of two code units is never cut in half.
class ReminderTextLengthFormatter extends TextInputFormatter {
  const ReminderTextLengthFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (text.length <= maxLength) return newValue;
    final previous = oldValue.text;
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
      // The text was already too long before this change (it cannot be
      // typed so); cut it at the limit.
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

/// The two optional texts of a reminder post, as the caption step and the
/// website's create-post page show them: "คอมเมนต์แรก" and "โน้ตถึงตัวเอง",
/// each with a hint, a line on what it is for and an `n/limit` counter.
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
    this.keyPrefix = 'reminder-post-texts',
  });

  final String firstComment;
  final String note;
  final ValueChanged<String> onFirstCommentChanged;
  final ValueChanged<String> onNoteChanged;
  final bool readOnly;

  /// False where the page already names the section above the card (the
  /// website's section header).
  final bool showTitle;

  /// Starts each field's and counter's key: `<prefix>-first-comment`,
  /// `<prefix>-note`, `<prefix>-first-comment-counter`, `<prefix>-note-counter`.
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
            if (widget.showTitle) ...[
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
              maxLength: reminderFirstCommentMaxLength,
              label: postDeeText(context, 'คอมเมนต์แรก', 'First comment'),
              hint: postDeeText(
                  context,
                  'ไม่บังคับ เช่น ราคา ช่องทางติดต่อ หรือลิงก์ร้าน',
                  'Optional, for example a price, a contact or a shop link'),
              helper: postDeeText(
                  context,
                  'หลังโพสต์เสร็จ คัดลอกคอมเมนต์นี้ไปวางใต้โพสต์ได้',
                  'After you post, you can copy this comment and paste it under your post.'),
              onChanged: widget.onFirstCommentChanged,
            ),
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
        ),
      );
}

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

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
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
            helper: PostDeeBalancedWrap(
                child: Text(keepWordsTogether(helper),
                    style: AppTheme.captionText)),
            counter: Text('${value.text.length}/$maxLength',
                key: counterKey, style: AppTheme.captionText),
          ),
        ),
      );
}

/// Review's lines for the two texts of a reminder post: once for the post,
/// under its channels, only for the texts that were written. Nothing when
/// neither was.
class ReminderPostTextsSummary extends StatelessWidget {
  const ReminderPostTextsSummary({
    super.key,
    required this.firstComment,
    required this.note,
  });

  final String firstComment;
  final String note;

  @override
  Widget build(BuildContext context) {
    final comment = firstComment.trim();
    final ownNote = note.trim();
    if (comment.isEmpty && ownNote.isEmpty) return const SizedBox.shrink();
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
            const SizedBox(height: AppTheme.spaceSm),
            entry(postDeeText(context, 'คอมเมนต์แรก', 'First comment'), comment,
                'publish-review-reminder-first-comment'),
          ],
          if (ownNote.isNotEmpty) ...[
            const SizedBox(height: AppTheme.spaceSm),
            entry(postDeeText(context, 'โน้ตถึงตัวเอง', 'Note to self'),
                ownNote, 'publish-review-reminder-note'),
          ],
        ],
      ),
    );
  }
}
