import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';

/// Lists the Facebook Pages a just-connected Facebook login can post to and
/// returns the one the member taps, or null when the sheet is closed.
Future<SocialFacebookPageOption?> showFacebookPageChoiceSheet({
  required BuildContext context,
  required List<SocialFacebookPageOption> pages,
}) =>
    showPostDeeSheet<SocialFacebookPageOption>(
      context: context,
      builder: (sheetContext) => _FacebookPageChoiceSheet(pages: pages),
    );

class _FacebookPageChoiceSheet extends StatelessWidget {
  const _FacebookPageChoiceSheet({required this.pages});

  final List<SocialFacebookPageOption> pages;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: const ValueKey('facebook-page-choice-sheet'),
          padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeSheetHeader(
                title: postDeeText(
                    context, 'เลือกเพจ Facebook', 'Choose a Facebook Page'),
                subtitle: keepWordsTogether(postDeeText(
                    context,
                    'บัญชี Facebook นี้ดูแลหลายเพจ เลือกเพจที่จะให้ PostDee โพสต์',
                    'This Facebook account manages several Pages. Choose the Page PostDee should post to.')),
                titleMaxLines: null,
                subtitleMaxLines: null,
                closeKey: const ValueKey('facebook-page-choice-close'),
              ),
              for (var index = 0; index < pages.length; index++) ...[
                if (index > 0)
                  Divider(
                      height: 1,
                      indent: AppTheme.spaceLg,
                      endIndent: AppTheme.spaceLg,
                      color: AppTheme.borderSoft),
                _FacebookPageRow(
                  key: ValueKey('facebook-page-option-${pages[index].id}'),
                  page: pages[index],
                  onTap: () => Navigator.of(context).pop(pages[index]),
                ),
              ],
            ],
          ),
        ),
      );
}

class _FacebookPageRow extends StatelessWidget {
  const _FacebookPageRow({super.key, required this.page, required this.onTap});

  final SocialFacebookPageOption page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: PostDeePressFeedback(
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceSm),
                child: Row(children: [
                  _FacebookPageAvatar(page: page),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                    child: PostDeeBalancedWrap(child: Text(page.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.bodyStrong)),
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _FacebookPageAvatar extends StatelessWidget {
  const _FacebookPageAvatar({required this.page});

  static const double _size = 40;

  final SocialFacebookPageOption page;

  Widget _placeholder() => Container(
        key: ValueKey('facebook-page-avatar-placeholder-${page.id}'),
        width: _size,
        height: _size,
        decoration:
            BoxDecoration(color: AppTheme.glassDeep, shape: BoxShape.circle),
        child: Icon(Icons.flag_outlined, size: 20, color: AppTheme.textMuted),
      );

  @override
  Widget build(BuildContext context) {
    final url = page.avatarUrl;
    if (url == null) return _placeholder();
    return ClipOval(
      child: SizedBox.square(
        dimension: _size,
        child: Image.network(
          url,
          key: ValueKey('facebook-page-avatar-${page.id}'),
          fit: BoxFit.cover,
          cacheWidth: 120,
          excludeFromSemantics: true,
          frameBuilder: (context, child, frame, synchronouslyLoaded) =>
              synchronouslyLoaded || frame != null ? child : _placeholder(),
          errorBuilder: (context, error, stackTrace) => _placeholder(),
        ),
      ),
    );
  }
}
