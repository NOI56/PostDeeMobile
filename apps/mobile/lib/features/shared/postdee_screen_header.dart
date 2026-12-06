import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';

/// The one title row every bottom-tab screen uses: a large title on the
/// leading edge and optional actions on the trailing edge. No tagline.
///
/// Pushed screens use an [AppBar] (themed in [AppTheme]); full-screen flows
/// use a close button plus [AppTheme.sectionTitle]. Keeping these three
/// patterns is what makes screens read as one app.
class PostDeeScreenHeader extends StatelessWidget {
  const PostDeeScreenHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.titleKey,
  });

  final String title;
  final List<Widget> actions;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: PostDeeBalancedWrap(child: Text(
                title,
                key: titleKey,
                style: AppTheme.screenTitle,
              )),
            ),
          ),
          for (var index = 0; index < actions.length; index++) ...[
            if (index > 0) const SizedBox(width: AppTheme.spaceSm),
            actions[index],
          ],
        ],
      ),
    );
  }
}
