import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'uploader_localizations.dart';

/// The drafts sheet's storage and backup disclosure, collapsed by default.
///
/// The wording is a data-handling disclosure, so it stays reachable unchanged
/// behind "How drafts are stored" instead of filling the top of the sheet.
class DraftStorageDisclosure extends StatefulWidget {
  const DraftStorageDisclosure({super.key});

  @override
  State<DraftStorageDisclosure> createState() => _DraftStorageDisclosureState();
}

class _DraftStorageDisclosureState extends State<DraftStorageDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.labelText.copyWith(color: AppTheme.textSecondary);
    final details = _expanded
        ? Padding(
            key: const ValueKey('uploader-drafts-storage-details'),
            padding: const EdgeInsets.only(bottom: AppTheme.spaceSm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UploaderText(
                  'ยังไม่อัปโหลด ไม่ส่งไปโซเชียล และไม่ใช้เครดิตโพสต์',
                  style: style,
                ),
                const SizedBox(height: AppTheme.spaceXs),
                UploaderText(
                  'ฉบับร่างเก็บสำเนาคลิปและหน้าปกไว้ในเครื่องนี้เท่านั้น '
                  'เปิดจากเครื่องอื่นไม่ได้ และอาจถูกรวมในข้อมูลสำรองของเครื่อง',
                  style: style,
                ),
              ],
            ),
          )
        : const SizedBox(width: double.infinity);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          button: true,
          expanded: _expanded,
          child: InkWell(
            key: const ValueKey('uploader-drafts-storage-toggle'),
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            onTap: () => setState(() => _expanded = !_expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
              ),
              child: Row(
                children: [
                  Flexible(
                    child: PostDeeBalancedWrap(child: Text(
                      uploaderText(context, 'ฉบับร่างเก็บอย่างไร',
                          'How drafts are stored'),
                      style: style.copyWith(fontWeight: FontWeight.w600),
                    )),
                  ),
                  const SizedBox(width: AppTheme.spaceXs),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: AppTheme.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (MediaQuery.disableAnimationsOf(context))
          details
        else
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: details,
          ),
      ],
    );
  }
}
