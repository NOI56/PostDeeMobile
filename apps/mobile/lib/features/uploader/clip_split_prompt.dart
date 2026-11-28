import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'uploader_localizations.dart';

/// The clip step's quiet way into the split plan, under the length card:
/// one tappable row that says what splitting does. Advisory only: opening a
/// plan never writes media or consumes post units.
class ClipSplitPrompt extends StatelessWidget {
  const ClipSplitPrompt({
    super.key,
    required this.onOpen,
    this.needsSubmissionRecovery = false,
  });

  /// Opens the split plan; null shows the row disabled.
  final VoidCallback? onOpen;

  /// An earlier send must be checked first: the row says so instead of
  /// describing the split.
  final bool needsSubmissionRecovery;

  @override
  Widget build(BuildContext context) {
    final enabled = onOpen != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      side: BorderSide(color: AppTheme.border),
    );
    final detail = needsSubmissionRecovery
        ? uploaderText(
            context,
            'เคยเริ่มส่งคลิปนี้แล้ว ดูรายการโพสต์ก่อนแบ่ง จะได้ไม่โพสต์ซ้ำ',
            'This video was already being sent. Check your post list before splitting, so nothing is posted twice.')
        : uploaderText(
            context,
            'แบ่งคลิปยาวเป็นหลายตอน แล้วโพสต์ทุกช่องทางได้ในครั้งเดียว ตั้งแคปชั่นและเวลาได้เหมือนเดิม',
            'Split a long video into short parts and post them to every channel at once, with captions and times set as usual.');
    return PostDeePressFeedback(
      key: const ValueKey('uploader-clip-split-prompt'),
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Semantics(
          button: true,
          enabled: enabled,
          child: Material(
            color: AppTheme.glass,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('uploader-clip-split-open'),
              onTap: onOpen,
              customBorder: shape,
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spaceMd),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTheme.mint,
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      ),
                      child: Icon(Icons.view_agenda_outlined,
                          size: 22, color: AppTheme.accentCyanInk),
                    ),
                    const SizedBox(width: AppTheme.spaceMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            keepWordsTogether(uploaderText(
                                context, 'แบ่งเป็นหลายตอน', 'Split into parts')),
                            style: AppTheme.bodyStrong,
                          ),
                          const SizedBox(height: 2),
                          Text(keepWordsTogether(detail),
                              style: AppTheme.labelText),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceSm),
                    Icon(Icons.chevron_right_rounded,
                        color: AppTheme.textSecondary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
